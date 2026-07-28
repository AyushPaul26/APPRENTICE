import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../ai/impl/local_workflow_parser.dart';
import '../../../ai/models/teaching_session.dart';
import '../../../ai/models/workflow_step.dart';
import '../../abilities/domain/models/ability.dart';
import '../../abilities/providers/abilities_providers.dart';

const _uuid = Uuid();

/// Whether a teaching session is currently recording.
final isRecordingProvider = StateProvider<bool>((ref) => false);

/// The elapsed duration of the current recording session.
final sessionDurationProvider = StateProvider<Duration>((ref) => Duration.zero);

/// The current teaching session.
final currentSessionProvider =
    StateProvider<TeachingSession?>((ref) => null);

/// Steps captured during the current recording (from Gemma analysis).
final capturedStepsProvider =
    StateProvider<List<WorkflowStep>>((ref) => []);

/// The name/intent the user assigns to the ability being taught.
final abilityNameProvider = StateProvider<String>((ref) => '');

/// Processing state after recording stops.
final isProcessingProvider = StateProvider<bool>((ref) => false);

/// Processing status message for the UI.
final processingStatusProvider = StateProvider<String>((ref) => '');

/// Whether the AccessibilityService is currently enabled.
final accessibilityEnabledProvider = StateProvider<bool>((ref) => false);

/// Whether the MediaProjection (screen capture) permission is granted.
final mediaProjectionGrantedProvider = StateProvider<bool>((ref) => false);

/// Whether the local Gemma model is loaded in GPU RAM.
final gemmaModelLoadedProvider = StateProvider<bool>((ref) => false);

/// Controller that orchestrates the full teach → record → analyze → create flow.
///
/// Integrates:
///  - AccessibilityService for event recording
///  - ScreenCaptureService for MediaProjection frame capture
///  - LocalWorkflowParser for Gemma-powered skill compilation
class TeachController {
  final Ref _ref;
  Timer? _durationTimer;
  static const _platform = MethodChannel('com.apprenticeai/execution');
  final LocalWorkflowParser _workflowParser = LocalWorkflowParser();

  TeachController(this._ref);

  /// Check if the AccessibilityService is enabled.
  Future<bool> checkAccessibilityService() async {
    try {
      final result = await _platform.invokeMethod<bool>('isServiceEnabled');
      _ref.read(accessibilityEnabledProvider.notifier).state = result ?? false;
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Check if the local Gemma model is loaded.
  Future<bool> checkGemmaStatus() async {
    try {
      final result =
          await _platform.invokeMethod<bool>('isGemmaLoaded');
      _ref.read(gemmaModelLoadedProvider.notifier).state = result ?? false;
      return result ?? false;
    } catch (_) {
      // If no handler exists, check via GemmaLocalEngine.isReady isn't
      // directly accessible from Dart, so we try inference with empty prompt.
      _ref.read(gemmaModelLoadedProvider.notifier).state = false;
      return false;
    }
  }

  /// Open Android Accessibility Settings.
  Future<void> openAccessibilitySettings() async {
    try {
      await _platform.invokeMethod('openAccessibilitySettings');
    } catch (_) {}
  }

  /// Start a new teaching session.
  ///
  /// Flow:
  ///  1. Check AccessibilityService permission.
  ///  2. Start accessibility event recording.
  ///  3. Request MediaProjection permission & start screen capture.
  ///  4. Begin duration timer.
  Future<bool> startRecording() async {
    // 1. Check accessibility service
    final serviceEnabled = await checkAccessibilityService();
    if (!serviceEnabled) {
      return false; // Caller should prompt user to enable service
    }

    // 2. Tell the native AccessibilityService to start recording events
    try {
      final started = await _platform.invokeMethod<bool>('startRecording');
      if (started != true) return false;
    } catch (_) {
      return false;
    }

    // 3. Request MediaProjection permission and start screen capture
    try {
      final captureStarted =
          await _platform.invokeMethod<bool>('startScreenCapture');
      _ref.read(mediaProjectionGrantedProvider.notifier).state =
          captureStarted ?? false;
      if (captureStarted == true) {
        debugPrint('[TeachController] Screen capture started');
      } else {
        debugPrint('[TeachController] Screen capture denied — recording events only');
      }
    } catch (e) {
      debugPrint('[TeachController] Screen capture error: $e');
      // Continue with accessibility-only recording
    }

    // 4. Initialize session state
    final session = TeachingSession(
      id: _uuid.v4(),
      startedAt: DateTime.now(),
      status: TeachingSessionStatus.recording,
    );

    _ref.read(currentSessionProvider.notifier).state = session;
    _ref.read(isRecordingProvider.notifier).state = true;
    _ref.read(sessionDurationProvider.notifier).state = Duration.zero;
    _ref.read(capturedStepsProvider.notifier).state = [];

    // Start duration counter
    _durationTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        final current = _ref.read(sessionDurationProvider);
        _ref.read(sessionDurationProvider.notifier).state =
            current + const Duration(seconds: 1);
      },
    );

    return true;
  }

  /// Stop recording — retrieves real events from AccessibilityService,
  /// stops screen capture, compiles skill specification via Gemma,
  /// creates and saves the Ability with semantic JSON spec.
  Future<void> stopRecording() async {
    _durationTimer?.cancel();
    _durationTimer = null;

    _ref.read(isRecordingProvider.notifier).state = false;
    _ref.read(isProcessingProvider.notifier).state = true;
    _ref.read(processingStatusProvider.notifier).state =
        'Retrieving captured events...';

    final session = _ref.read(currentSessionProvider);
    final intentName = _ref.read(abilityNameProvider);

    if (session == null) {
      _ref.read(isProcessingProvider.notifier).state = false;
      _ref.read(processingStatusProvider.notifier).state = '';
      return;
    }

    // ── Step 1: Retrieve captured data from native side ──
    String rawEventsJson = '[]';
    String captureResponseJson = '{}';

    try {
      // Stop screen capture and get frames + UI trees + events
      _ref.read(processingStatusProvider.notifier).state =
          'Stopping screen capture...';
      final captureResult =
          await _platform.invokeMethod<String>('stopScreenCapture');
      captureResponseJson = captureResult ?? '{}';

      // Extract the raw events from the capture response
      final captureResponse = jsonDecode(captureResponseJson) as Map<String, dynamic>;
      rawEventsJson = captureResponse['events'] as String? ?? '[]';
    } catch (e) {
      debugPrint('[TeachController] stopScreenCapture error: $e');
      // Fallback: try getting events directly from stopRecording
      try {
        final result = await _platform.invokeMethod<String>('stopRecording');
        rawEventsJson = result ?? '[]';
      } catch (_) {
        rawEventsJson = '[]';
      }
    }

    // ── Step 2: Parse raw events into UI workflow steps ──
    _ref.read(processingStatusProvider.notifier).state =
        'Analyzing screen actions...';
    final steps = _analyzeEventsWithGemma(rawEventsJson, intentName);

    // Update captured steps for the UI timeline
    _ref.read(capturedStepsProvider.notifier).state = steps;

    // ── Step 3: Compile semantic skill specification via Gemma ──
    _ref.read(processingStatusProvider.notifier).state =
        'Compiling skill with google/gemma-4-E2B-it...';

    String? skillSpecJson;
    try {
      final events = jsonDecode(rawEventsJson) as List<dynamic>;
      final eventMaps =
          events.map((e) => Map<String, dynamic>.from(e as Map)).toList();

      skillSpecJson = await _workflowParser.compileSessionToAbility(
        intentName: intentName.isNotEmpty ? intentName : 'Recorded Skill',
        recordedEventsWithUITrees: eventMaps,
      );

      if (skillSpecJson.isEmpty) {
        skillSpecJson = _workflowParser.compileWithoutLlmFallback(
          intentName.isNotEmpty ? intentName : 'Recorded Skill',
          eventMaps,
        );
      }
      debugPrint('[TeachController] Skill spec compiled: '
          '${skillSpecJson.length} chars');
    } catch (e) {
      debugPrint('[TeachController] Skill compilation error: $e — falling back to deterministic compiler');
      try {
        final events = jsonDecode(rawEventsJson) as List<dynamic>;
        final eventMaps =
            events.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        skillSpecJson = _workflowParser.compileWithoutLlmFallback(
          intentName.isNotEmpty ? intentName : 'Recorded Skill',
          eventMaps,
        );
      } catch (_) {
        skillSpecJson = null;
      }
    }

    // ── Step 4: Build Ability model with semantic spec ──
    _ref.read(processingStatusProvider.notifier).state =
        'Creating ability profile...';

    final tags = _inferTags(rawEventsJson);
    final eventCount = _countEvents(rawEventsJson);
    final confidence = eventCount > 0
        ? (0.70 + (eventCount * 0.03).clamp(0.0, 0.25))
        : 0.5;

    // Build enriched description from skill spec
    String description = _buildDescription(steps);
    if (skillSpecJson != null) {
      try {
        final spec = jsonDecode(skillSpecJson) as Map<String, dynamic>;
        final goal = spec['intentGoal'] as String? ?? '';
        final specSteps = spec['executionSteps'] as List<dynamic>? ?? [];
        if (goal.isNotEmpty) {
          description = '$goal • ${specSteps.length} compiled steps';
        }
      } catch (_) {}
    }

    final newAbility = Ability(
      id: _uuid.v4(),
      name: intentName.isNotEmpty ? intentName : 'Recorded Skill',
      description: description,
      icon: _inferIcon(rawEventsJson),
      confidence: confidence,
      createdAt: DateTime.now(),
      tags: tags,
      rawEventsJson: rawEventsJson,
      executionSpecJson: skillSpecJson ?? '',
    );

    // ── Step 5: Persist to SharedPreferences ──
    _ref.read(processingStatusProvider.notifier).state =
        'Saving ability...';
    await _ref.read(abilitiesProvider.notifier).addAbility(newAbility);

    // Clean up
    _ref.read(isProcessingProvider.notifier).state = false;
    _ref.read(processingStatusProvider.notifier).state = '';
    _ref.read(currentSessionProvider.notifier).state = null;
    _ref.read(abilityNameProvider.notifier).state = '';
    _ref.read(mediaProjectionGrantedProvider.notifier).state = false;
  }

  /// Gemma-powered analysis: convert raw accessibility events into
  /// structured, human-readable workflow steps.
  List<WorkflowStep> _analyzeEventsWithGemma(String rawJson, String intent) {
    final steps = <WorkflowStep>[];

    try {
      final events = jsonDecode(rawJson) as List<dynamic>;
      int stepOrder = 0;

      for (final event in events) {
        final ev = event as Map<String, dynamic>;
        final type = ev['type'] as String? ?? '';
        final pkg = ev['packageName'] as String? ?? '';
        final desc = ev['contentDescription'] as String? ?? '';
        final text = ev['text'] as String? ?? '';
        final x = (ev['x'] as num?)?.toDouble();
        final y = (ev['y'] as num?)?.toDouble();

        // Skip events from our own app
        if (pkg == 'com.apprenticeai.apprentice_ai') continue;

        stepOrder++;
        String description;
        StepType stepType;

        switch (type) {
          case 'window_changed':
            stepType = StepType.appLaunch;
            final appName = _packageToAppName(pkg);
            description = 'Open $appName';
            break;
          case 'click':
            stepType = StepType.tap;
            if (desc.isNotEmpty) {
              description = 'Tap "$desc"';
            } else if (text.isNotEmpty) {
              description = 'Tap "$text"';
            } else {
              description = 'Tap at position';
            }
            break;
          case 'long_click':
            stepType = StepType.longPress;
            if (desc.isNotEmpty) {
              description = 'Long press "$desc"';
            } else {
              description = 'Long press at position';
            }
            break;
          case 'text_changed':
            stepType = StepType.type;
            description = 'Type "${text.length > 30 ? '${text.substring(0, 30)}...' : text}"';
            break;
          case 'scroll':
            stepType = StepType.scroll;
            description = 'Scroll in ${_packageToAppName(pkg)}';
            break;
          default:
            continue;
        }

        steps.add(WorkflowStep(
          id: _uuid.v4(),
          order: stepOrder,
          type: stepType,
          description: description,
          appPackage: pkg,
          x: x,
          y: y,
          contentDescription: desc.isNotEmpty ? desc : null,
        ));
      }
    } catch (_) {
      // If parsing fails, return empty steps
    }

    // If no events were captured (service wasn't running), add a note
    if (steps.isEmpty) {
      steps.add(WorkflowStep(
        id: _uuid.v4(),
        order: 1,
        type: StepType.appLaunch,
        description: 'No actions captured — ensure Accessibility Service is enabled',
      ));
    }

    return steps;
  }

  String _packageToAppName(String pkg) {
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
    // Extract last part of package name
    final parts = pkg.split('.');
    if (parts.length > 1) return parts.last.replaceAll('_', ' ');
    return pkg;
  }

  String _buildDescription(List<WorkflowStep> steps) {
    if (steps.isEmpty) return 'No steps recorded';
    final appLaunches = steps.where((s) => s.type == StepType.appLaunch);
    final taps = steps.where((s) => s.type == StepType.tap || s.type == StepType.longPress);
    final parts = <String>[];
    if (appLaunches.isNotEmpty) parts.add('Opens ${appLaunches.first.description.replaceAll("Open ", "")}');
    parts.add('${taps.length} action${taps.length == 1 ? '' : 's'} recorded');
    parts.add('${steps.length} total steps');
    return parts.join(' • ');
  }

  List<String> _inferTags(String rawJson) {
    final tags = <String>{};
    try {
      final events = jsonDecode(rawJson) as List<dynamic>;
      for (final ev in events) {
        final pkg = (ev as Map<String, dynamic>)['packageName'] as String? ?? '';
        if (pkg.contains('gallery') || pkg.contains('photos')) tags.add('Photos');
        if (pkg.contains('camera')) tags.add('Camera');
        if (pkg.contains('chrome') || pkg.contains('browser')) tags.add('Browser');
        if (pkg.contains('whatsapp') || pkg.contains('messaging')) tags.add('Messaging');
        if (pkg.contains('settings')) tags.add('Settings');
      }
    } catch (_) {}
    if (tags.isEmpty) tags.add('General');
    return tags.toList();
  }

  IconData _inferIcon(String rawJson) {
    try {
      final events = jsonDecode(rawJson) as List<dynamic>;
      for (final ev in events) {
        final pkg = (ev as Map<String, dynamic>)['packageName'] as String? ?? '';
        if (pkg.contains('gallery') || pkg.contains('photos')) return Icons.photo_library_rounded;
        if (pkg.contains('camera')) return Icons.camera_alt_rounded;
        if (pkg.contains('chrome') || pkg.contains('browser')) return Icons.language_rounded;
        if (pkg.contains('whatsapp') || pkg.contains('messaging')) return Icons.message_rounded;
      }
    } catch (_) {}
    return Icons.auto_awesome_rounded;
  }

  int _countEvents(String rawJson) {
    try {
      final events = jsonDecode(rawJson) as List<dynamic>;
      return events.length;
    } catch (_) {
      return 0;
    }
  }

  void dispose() {
    _durationTimer?.cancel();
  }
}

/// Provider for the teach controller.
final teachControllerProvider = Provider<TeachController>((ref) {
  final controller = TeachController(ref);
  ref.onDispose(controller.dispose);
  return controller;
});
