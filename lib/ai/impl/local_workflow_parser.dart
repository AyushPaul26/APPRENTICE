import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../engine/workflow_parser.dart';
import '../models/teaching_session.dart';
import '../models/workflow_step.dart';

/// Concrete [WorkflowParser] that transforms a teaching session
/// into structured workflow steps.
///
/// Also contains the **Skill Compiler Pipeline** — [compileSessionToAbility] —
/// which converts recorded screen frames + Accessibility UI trees into a
/// structured, generalized "Ability" model using Gemma prompts.
class LocalWorkflowParser implements WorkflowParser {
  static const _uuid = Uuid();
  static const _platform = MethodChannel('com.apprenticeai/execution');

  // System, keyboard, and launcher packages to always ignore.
  static const _systemPackages = [
    'com.apprenticeai.apprentice_ai',
    'com.android.systemui',
    'com.samsung.android.honeyboard',
    'com.samsung.android.inputmethod',
    'com.google.android.inputmethod.latin',
    'com.sec.android.app.launcher',
    'com.google.android.apps.nexuslauncher',
    'com.android.launcher',
    'com.samsung.android.app.launcher',
    'android',
  ];

  /// Returns true if [pkg] belongs to the OS, a keyboard, or a launcher.
  bool _isSystemPackage(String pkg) {
    if (pkg.isEmpty) return true;
    final lower = pkg.toLowerCase();
    return _systemPackages.any((sys) =>
        lower == sys.toLowerCase() ||
        lower.startsWith('${sys.toLowerCase()}.'));
  }

  // ════════════════════════════════════════════════════════════
  //  Skill Compiler Pipeline
  // ════════════════════════════════════════════════════════════

  /// Compile a sequence of recorded accessibility events into a
  /// **Semantic Skill Specification** JSON string.
  ///
  /// The deterministic plan is always the ground truth. Gemma is only
  /// allowed to enrich display metadata (abilityName, intentGoal).
  Future<String> compileSessionToAbility({
    required String intentName,
    required List<Map<String, dynamic>> recordedEventsWithUITrees,
  }) async {
    final deterministic = _compileWithoutLlm(
      intentName,
      recordedEventsWithUITrees,
    );
    final prompt = _buildCompilerPrompt(
      intentName,
      recordedEventsWithUITrees,
    );

    try {
      final result = await _platform.invokeMethod<String>(
        'runGemmaInference',
        {'prompt': prompt},
      );
      if (result != null && result.isNotEmpty) {
        final json = _extractJson(result);
        if (json != null) {
          final parsed = jsonDecode(json) as Map<String, dynamic>;
          return _mergeModelMetadata(deterministic, parsed);
        }
      }
    } on PlatformException catch (_) {
      // Local model is optional; retain the deterministic plan.
    } catch (_) {
      // Malformed model output must never make a learned ability non-runnable.
    }

    return deterministic;
  }

  /// Retain the recorded plan and accept only safe, display-only LLM metadata.
  String _mergeModelMetadata(
    String deterministicJson,
    Map<String, dynamic> modelSpec,
  ) {
    final stable = Map<String, dynamic>.from(
      jsonDecode(deterministicJson) as Map<String, dynamic>,
    );
    for (final key in const ['abilityName', 'intentGoal']) {
      final value = modelSpec[key];
      if (value is String && value.trim().isNotEmpty && value.length <= 240) {
        stable[key] = value.trim();
      }
    }
    return jsonEncode(stable);
  }

  /// Public fallback compiler when Gemma LLM is unavailable or fails.
  String compileWithoutLlmFallback(
    String intentName,
    List<Map<String, dynamic>> events,
  ) {
    return _compileWithoutLlm(intentName, events);
  }

  /// Build a lightweight prompt for Gemma.
  String _buildCompilerPrompt(
    String intentName,
    List<Map<String, dynamic>> events,
  ) {
    final buffer = StringBuffer();

    buffer.writeln('System: You are google/gemma-4-E2B-it running on-device as a Skill Compiler.');
    buffer.writeln('Convert the recorded user action sequence into a generalized, reusable Semantic Skill Specification.');
    buffer.writeln();
    buffer.writeln('User Intent: "$intentName"');
    buffer.writeln();
    buffer.writeln('Recorded Actions:');

    final collapsed = _collapseTextChangedEvents(events);

    int stepNum = 0;
    for (final event in collapsed) {
      final type = (event['type'] as String? ?? 'unknown').toUpperCase();
      final pkg = event['packageName'] as String? ?? '';
      final desc = event['contentDescription'] as String? ?? '';
      final text = event['text'] as String? ?? '';
      final viewId = event['viewId'] as String? ?? event['viewIdResourceName'] as String? ?? '';

      // Skip system / keyboard / launcher / own app
      if (_isSystemPackage(pkg)) continue;

      stepNum++;
      if (type == 'WINDOW_CHANGED' || type == 'LAUNCH_APP') {
        buffer.writeln('Step $stepNum: LAUNCH_APP -> Package: $pkg');
      } else {
        buffer.writeln(
          'Step $stepNum: $type -> text: "$text", contentDescription: "$desc", viewId: "$viewId"',
        );
      }
    }

    buffer.writeln();
    buffer.writeln('Output a STRICT JSON object with this exact schema (no markdown, no explanation):');
    buffer.writeln('{');
    buffer.writeln('  "abilityName": "<human-readable skill name>",');
    buffer.writeln('  "targetPackage": "<primary app package name>",');
    buffer.writeln('  "intentGoal": "<one-sentence description>",');
    buffer.writeln('  "executionSteps": [');
    buffer.writeln('    {');
    buffer.writeln('      "stepNumber": 1,');
    buffer.writeln('      "actionType": "LAUNCH_APP | CLICK | LONG_PRESS | TYPE | SCROLL | WAIT",');
    buffer.writeln('      "packageName": "<optional, for LAUNCH_APP>",');
    buffer.writeln('      "targetSelector": {');
    buffer.writeln('        "text": "<visible text>",');
    buffer.writeln('        "contentDescription": "<accessibility label, supports * wildcards>",');
    buffer.writeln('        "viewId": "<view ID suffix>",');
    buffer.writeln('        "fallbackIndex": 0');
    buffer.writeln('      },');
    buffer.writeln('      "inputText": "<optional, for TYPE actions>",');
    buffer.writeln('      "description": "<human-readable step description>"');
    buffer.writeln('    }');
    buffer.writeln('  ]');
    buffer.writeln('}');

    final promptStr = buffer.toString();
    if (promptStr.length > 3000) {
      return promptStr.substring(0, 3000);
    }
    return promptStr;
  }

  /// Extract the first valid JSON object from a potentially messy LLM response.
  String? _extractJson(String response) {
    try {
      jsonDecode(response);
      return response.trim();
    } catch (_) {}

    final start = response.indexOf('{');
    final end = response.lastIndexOf('}');
    if (start >= 0 && end > start) {
      final candidate = response.substring(start, end + 1);
      try {
        jsonDecode(candidate);
        return candidate;
      } catch (_) {}
    }

    return null;
  }

  // ════════════════════════════════════════════════════════════
  //  Deterministic Compiler
  // ════════════════════════════════════════════════════════════

  /// Converts raw accessibility events into the Semantic Skill Specification
  /// schema using rule-based heuristics instead of LLM inference.
  String _compileWithoutLlm(
    String intentName,
    List<Map<String, dynamic>> events,
  ) {
    // ── Phase 1: Pre-process events ──
    // Filter out all system packages first, then collapse text bursts.
    final filtered = events.where((e) {
      final pkg = e['packageName'] as String? ?? '';
      return !_isSystemPackage(pkg);
    }).toList();

    final normalized = _collapseTextChangedEvents(filtered);

    // ── Phase 2: Identify the primary target package ──
    String? primaryPackage;
    for (final event in normalized) {
      final pkg = event['packageName'] as String? ?? '';
      if (pkg.isNotEmpty && !_isSystemPackage(pkg)) {
        primaryPackage = pkg;
        break;
      }
    }

    // ── Phase 3: Convert events to steps ──
    final steps = <Map<String, dynamic>>[];
    String? lastLaunchedPackage;

    for (final event in normalized) {
      final type = event['type'] as String? ?? '';
      final pkg = event['packageName'] as String? ?? '';
      final desc = event['contentDescription'] as String? ?? '';
      final text = event['text'] as String? ?? '';
      final viewId = event['viewId'] as String? ?? event['viewIdResourceName'] as String? ?? '';
      final className = event['className'] as String? ?? '';
      final recordedX = event['x'] as num?;
      final recordedY = event['y'] as num?;
      final normalizedX = event['normalizedX'] as num?;
      final normalizedY = event['normalizedY'] as num?;

      switch (type) {
        case 'window_changed':
          // Only emit LAUNCH_APP on actual package transitions.
          if (pkg.isEmpty || pkg == lastLaunchedPackage) continue;
          lastLaunchedPackage = pkg;
          steps.add({
            'actionType': 'LAUNCH_APP',
            'packageName': pkg,
            'description': 'Open ${_packageToFriendlyName(pkg)}',
          });
          break;

        case 'click':
          final selector = _buildSelector(
            text: text,
            desc: desc,
            viewId: viewId,
            className: className,
            recordedX: recordedX,
            recordedY: recordedY,
            normalizedX: normalizedX,
            normalizedY: normalizedY,
          );
          steps.add({
            'actionType': 'CLICK',
            'targetSelector': selector,
            'description': _describeClick(text, desc, className),
          });
          break;

        case 'long_click':
          final selector = _buildSelector(
            text: text,
            desc: desc,
            viewId: viewId,
            className: className,
            recordedX: recordedX,
            recordedY: recordedY,
            normalizedX: normalizedX,
            normalizedY: normalizedY,
          );
          steps.add({
            'actionType': 'LONG_PRESS',
            'targetSelector': selector,
            'description': 'Long press ${desc.isNotEmpty ? '"$desc"' : 'element'}',
          });
          break;

        case 'text_changed':
          // Only emit TYPE if there is actual text to type.
          if (text.isEmpty) continue;
          steps.add({
            'actionType': 'TYPE',
            'targetSelector': _buildSelector(
              text: '',
              desc: desc,
              viewId: viewId,
              className: className.isNotEmpty ? className : 'android.widget.EditText',
              recordedX: recordedX,
              recordedY: recordedY,
              normalizedX: normalizedX,
              normalizedY: normalizedY,
            ),
            'inputText': text,
            'description': 'Enter "${text.length > 30 ? '${text.substring(0, 30)}...' : text}"',
          });
          break;

        case 'scroll':
          // Skip scroll events — they cause unwanted swipes during replay.
          continue;

        default:
          continue;
      }
    }

    // ── Phase 4: Guarantee LAUNCH_APP as step 1 ──
    if (steps.isEmpty ||
        steps.first['actionType'] != 'LAUNCH_APP' ||
        steps.first['packageName'] != primaryPackage) {
      steps.insert(0, {
        'actionType': 'LAUNCH_APP',
        'packageName': primaryPackage ?? 'com.unknown.app',
        'description': 'Open ${_packageToFriendlyName(primaryPackage ?? '')}',
      });
    }

    // ── Phase 5: Merge redundant steps ──
    final mergedSteps = _mergeRedundantSteps(steps);

    // ── Phase 6: Insert smart WAITs ──
    final withWaits = _insertSmartWaitSteps(mergedSteps);

    // ── Phase 7: Renumber ──
    for (int i = 0; i < withWaits.length; i++) {
      withWaits[i]['stepNumber'] = i + 1;
    }

    final spec = {
      'abilityName': _humanizeName(intentName),
      'targetPackage': primaryPackage ?? 'com.unknown.app',
      'intentGoal': intentName.isNotEmpty
          ? intentName
          : 'Perform the demonstrated workflow',
      'executionSteps': withWaits,
    };

    return jsonEncode(spec);
  }

  /// Build a target selector map from available UI element attributes.
  Map<String, dynamic> _buildSelector({
    required String text,
    required String desc,
    required String viewId,
    required String className,
    num? recordedX,
    num? recordedY,
    num? normalizedX,
    num? normalizedY,
  }) {
    final selector = <String, dynamic>{};

    if (text.isNotEmpty) selector['text'] = text;
    if (desc.isNotEmpty) {
      final genDesc = _generalizeContentDescription(desc);
      if (genDesc.isNotEmpty) {
        selector['contentDescription'] = genDesc;
      }
    }
    if (viewId.isNotEmpty) {
      selector['viewId'] = viewId;
    }

    if (recordedX != null && recordedY != null) {
      selector['recordedX'] = recordedX;
      selector['recordedY'] = recordedY;
      selector['x'] = recordedX;
      selector['y'] = recordedY;
      if (normalizedX != null && normalizedY != null) {
        selector['normalizedX'] = normalizedX;
        selector['normalizedY'] = normalizedY;
      }
    }

    if (className.isNotEmpty) selector['className'] = className;

    return selector;
  }

  /// Generalize content descriptions that contain dates, times, or
  /// numbered items to use wildcard patterns for reuse.
  String _generalizeContentDescription(String desc) {
    if (desc.trim().isEmpty) return '';
    var result = desc.replaceAll(
      RegExp(r'\b\d{1,2}[/\-]\d{1,2}[/\-]\d{2,4}\b'),
      '*',
    );
    result = result.replaceAll(
      RegExp(r'\b(?:January|February|March|April|May|June|July|August|September|October|November|December)\s+\d{1,2},?\s*\d{0,4}\b', caseSensitive: false),
      '*',
    );
    result = result.replaceAll(
      RegExp(r'\b\d{1,2}:\d{2}\s*(?:AM|PM|am|pm)?\b'),
      '*',
    );
    result = result.replaceAll(
      RegExp(r'(?:Photo|Item|Image|Video|File|Message)\s+\d+', caseSensitive: false),
      r'$0'.replaceAll(RegExp(r'\d+'), '*'),
    );
    
    final clean = result.replaceAll('*', '').trim();
    if (clean.isEmpty) {
      return '';
    }
    return result;
  }

  /// Generate a human-readable description for a click action.
  String _describeClick(String text, String desc, String className) {
    if (text.isNotEmpty) return 'Tap "$text"';
    if (desc.isNotEmpty) return 'Tap "$desc"';
    if (className.contains('ImageView')) return 'Tap image element';
    if (className.contains('Button')) return 'Tap button';
    return 'Tap element';
  }

  /// Humanize an intent name into a clean ability title.
  String _humanizeName(String intentName) {
    if (intentName.isEmpty) return 'Recorded Skill';
    return intentName
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  /// Convert a package name to a friendly app name.
  String _packageToFriendlyName(String pkg) {
    if (pkg.contains('gallery3d') || pkg.contains('gallery')) return 'Gallery';
    if (pkg.contains('photos')) return 'Google Photos';
    if (pkg.contains('camera')) return 'Camera';
    if (pkg.contains('chrome')) return 'Chrome';
    if (pkg.contains('whatsapp')) return 'WhatsApp';
    if (pkg.contains('instagram')) return 'Instagram';
    if (pkg.contains('youtube')) return 'YouTube';
    if (pkg.contains('settings')) return 'Settings';
    if (pkg.contains('dialer') || pkg.contains('phone')) return 'Phone';
    if (pkg.contains('messaging') || pkg.contains('mms')) return 'Messages';
    if (pkg.contains('chatgpt') || pkg.contains('openai')) return 'ChatGPT';
    if (pkg.contains('telegram')) return 'Telegram';
    final parts = pkg.split('.');
    if (parts.length > 1) return parts.last.replaceAll('_', ' ');
    return pkg;
  }

  /// Merge redundant steps (consecutive LAUNCH_APP for same package,
  /// duplicate clicks, consecutive TYPE).
  List<Map<String, dynamic>> _mergeRedundantSteps(
    List<Map<String, dynamic>> steps,
  ) {
    if (steps.length <= 1) return steps;

    final merged = <Map<String, dynamic>>[steps.first];

    for (int i = 1; i < steps.length; i++) {
      final prev = merged.last;
      final curr = steps[i];

      // Skip consecutive LAUNCH_APP for the same package
      if (prev['actionType'] == 'LAUNCH_APP' &&
          curr['actionType'] == 'LAUNCH_APP' &&
          prev['packageName'] == curr['packageName']) {
        continue;
      }

      // Skip consecutive duplicate CLICK steps (same target)
      if (prev['actionType'] == 'CLICK' && curr['actionType'] == 'CLICK') {
        final pSel = prev['targetSelector'] as Map<String, dynamic>?;
        final cSel = curr['targetSelector'] as Map<String, dynamic>?;
        if (pSel != null && cSel != null) {
          final pText = pSel['text'] ?? '';
          final cText = cSel['text'] ?? '';
          final pDesc = pSel['contentDescription'] ?? '';
          final cDesc = cSel['contentDescription'] ?? '';
          final pId = pSel['viewId'] ?? '';
          final cId = cSel['viewId'] ?? '';
          if ((pText.isNotEmpty && pText == cText) ||
              (pDesc.isNotEmpty && pDesc == cDesc) ||
              (pId.isNotEmpty && pId == cId)) {
            continue;
          }
        }
      }

      // Merge consecutive TYPE steps: keep the one with the longest text
      if (prev['actionType'] == 'TYPE' && curr['actionType'] == 'TYPE') {
        final prevText = prev['inputText'] as String? ?? '';
        final currText = curr['inputText'] as String? ?? '';
        if (currText.length >= prevText.length && currText.isNotEmpty) {
          merged[merged.length - 1] = curr;
        }
        continue;
      }

      merged.add(curr);
    }

    return merged;
  }

  /// Collapse consecutive text_changed events into one event with the
  /// longest non-empty text value.
  List<Map<String, dynamic>> _collapseTextChangedEvents(
    List<Map<String, dynamic>> events,
  ) {
    if (events.isEmpty) return events;

    final collapsed = <Map<String, dynamic>>[];

    for (int i = 0; i < events.length; i++) {
      final type = events[i]['type'] as String? ?? '';

      if (type == 'text_changed') {
        // Collect all consecutive text_changed events
        String bestText = events[i]['text'] as String? ?? '';
        Map<String, dynamic> bestEvent = Map<String, dynamic>.from(events[i]);
        int lastIdx = i;

        for (int j = i + 1; j < events.length; j++) {
          final nextType = events[j]['type'] as String? ?? '';
          if (nextType == 'text_changed') {
            lastIdx = j;
            final txt = events[j]['text'] as String? ?? '';
            // Keep the event with the longest non-empty text
            if (txt.isNotEmpty && txt.length >= bestText.length) {
              bestText = txt;
              bestEvent = Map<String, dynamic>.from(events[j]);
            }
          } else {
            break;
          }
        }

        // Only emit if there's actual text
        if (bestText.isNotEmpty) {
          bestEvent['text'] = bestText;
          collapsed.add(bestEvent);
        }
        i = lastIdx;
      } else {
        collapsed.add(events[i]);
      }
    }

    return collapsed;
  }

  /// Insert WAIT steps after LAUNCH_APP and before confirmation-like CLICKs.
  List<Map<String, dynamic>> _insertSmartWaitSteps(
    List<Map<String, dynamic>> steps,
  ) {
    if (steps.isEmpty) return steps;

    final withWaits = <Map<String, dynamic>>[];
    const confirmKeywords = [
      'delete', 'remove', 'confirm', 'send', 'submit', 'ok', 'yes',
      'move to', 'recycle', 'discard', 'apply', 'save', 'done',
    ];

    for (int i = 0; i < steps.length; i++) {
      final step = steps[i];
      final actionType = step['actionType'] as String? ?? '';

      withWaits.add(step);

      // After LAUNCH_APP, insert a WAIT for app content to load
      if (actionType == 'LAUNCH_APP') {
        withWaits.add({
          'stepNumber': 0,
          'actionType': 'WAIT',
          'durationMs': 2000,
          'description': 'Wait for app to load',
        });
      }

      // Before a confirmation-like CLICK, insert a short WAIT
      if (i + 1 < steps.length) {
        final nextStep = steps[i + 1];
        final nextAction = nextStep['actionType'] as String? ?? '';
        if (nextAction == 'CLICK') {
          final nextDesc = (nextStep['description'] as String? ?? '').toLowerCase();
          final nextSelector = nextStep['targetSelector'] as Map<String, dynamic>?;
          final nextText = (nextSelector?['text'] as String? ?? '').toLowerCase();
          final nextContentDesc = (nextSelector?['contentDescription'] as String? ?? '').toLowerCase();

          final combined = '$nextDesc $nextText $nextContentDesc';
          final isConfirmation = confirmKeywords.any((kw) => combined.contains(kw));
          if (isConfirmation) {
            withWaits.add({
              'stepNumber': 0,
              'actionType': 'WAIT',
              'durationMs': 1000,
              'description': 'Wait for UI to settle before confirmation',
            });
          }
        }
      }
    }

    return withWaits;
  }

  // ════════════════════════════════════════════════════════════
  //  Original WorkflowParser implementation
  // ════════════════════════════════════════════════════════════

  @override
  Future<List<WorkflowStep>> parse(TeachingSession session) async {
    await Future.delayed(const Duration(milliseconds: 800));

    final steps = <WorkflowStep>[];

    if (session.steps.isNotEmpty) {
      return session.steps;
    }

    final intent = session.userIntent ?? session.voiceTranscript ?? '';
    if (intent.isEmpty) {
      steps.add(WorkflowStep(
        id: _uuid.v4(),
        order: 1,
        type: StepType.tap,
        description: 'Perform the demonstrated action',
        estimatedDuration: const Duration(seconds: 2),
      ));
      return steps;
    }

    final keywords = intent.toLowerCase();

    steps.add(WorkflowStep(
      id: _uuid.v4(),
      order: 1,
      type: StepType.appLaunch,
      description: _inferAppName(keywords),
      estimatedDuration: const Duration(seconds: 3),
    ));

    steps.add(WorkflowStep(
      id: _uuid.v4(),
      order: 2,
      type: StepType.tap,
      description: _inferNavigation(keywords),
      estimatedDuration: const Duration(seconds: 2),
    ));

    if (keywords.contains('type') ||
        keywords.contains('enter') ||
        keywords.contains('search') ||
        keywords.contains('write')) {
      steps.add(WorkflowStep(
        id: _uuid.v4(),
        order: 3,
        type: StepType.type,
        description: 'Enter the required information',
        estimatedDuration: const Duration(seconds: 4),
      ));
    } else if (keywords.contains('scroll') || keywords.contains('find')) {
      steps.add(WorkflowStep(
        id: _uuid.v4(),
        order: 3,
        type: StepType.scroll,
        description: 'Find the target item',
        estimatedDuration: const Duration(seconds: 3),
      ));
    } else {
      steps.add(WorkflowStep(
        id: _uuid.v4(),
        order: 3,
        type: StepType.tap,
        description: 'Select the appropriate option',
        estimatedDuration: const Duration(seconds: 2),
      ));
    }

    if (keywords.contains('order') ||
        keywords.contains('send') ||
        keywords.contains('submit') ||
        keywords.contains('confirm') ||
        keywords.contains('book')) {
      steps.add(WorkflowStep(
        id: _uuid.v4(),
        order: 4,
        type: StepType.tap,
        description: 'Confirm and submit',
        estimatedDuration: const Duration(seconds: 2),
      ));
    }

    steps.add(WorkflowStep(
      id: _uuid.v4(),
      order: steps.length + 1,
      type: StepType.assertion,
      description: 'Verify the action completed successfully',
      estimatedDuration: const Duration(seconds: 1),
    ));

    return steps;
  }

  @override
  Future<bool> validate(List<WorkflowStep> steps) async {
    if (steps.isEmpty) return false;

    for (var i = 0; i < steps.length; i++) {
      if (steps[i].order != i + 1) return false;
    }

    final hasAction = steps.any((s) =>
        s.type == StepType.tap ||
        s.type == StepType.type ||
        s.type == StepType.swipe);
    return hasAction;
  }

  @override
  Future<List<WorkflowStep>> optimize(List<WorkflowStep> steps) async {
    if (steps.length <= 1) return steps;

    final optimized = <WorkflowStep>[];
    WorkflowStep? prevStep;

    for (final step in steps) {
      if (prevStep != null &&
          prevStep.type == StepType.tap &&
          step.type == StepType.tap &&
          prevStep.description == step.description) {
        continue;
      }

      if (step.type == StepType.wait &&
          prevStep?.type == StepType.wait) {
        continue;
      }

      optimized.add(WorkflowStep(
        id: step.id,
        order: optimized.length + 1,
        type: step.type,
        description: step.description,
        appPackage: step.appPackage,
        parameters: step.parameters,
        estimatedDuration: step.estimatedDuration,
      ));
      prevStep = step;
    }

    return optimized;
  }

  String _inferAppName(String keywords) {
    if (keywords.contains('coffee') || keywords.contains('starbucks')) {
      return 'Open Starbucks';
    } else if (keywords.contains('flight') || keywords.contains('airline')) {
      return 'Open airline app';
    } else if (keywords.contains('email') || keywords.contains('mail')) {
      return 'Open Gmail';
    } else if (keywords.contains('message') || keywords.contains('whatsapp')) {
      return 'Open WhatsApp';
    } else if (keywords.contains('photo') || keywords.contains('camera')) {
      return 'Open Camera';
    }
    return 'Open the target app';
  }

  String _inferNavigation(String keywords) {
    if (keywords.contains('order')) return 'Navigate to ordering section';
    if (keywords.contains('check-in') || keywords.contains('checkin')) {
      return 'Navigate to check-in';
    }
    if (keywords.contains('compose') || keywords.contains('new')) {
      return 'Start a new action';
    }
    return 'Navigate to the target screen';
  }
}
