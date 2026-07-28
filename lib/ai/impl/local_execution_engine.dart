import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../../features/abilities/domain/models/ability.dart';
import '../engine/execution_engine.dart';
import '../impl/local_workflow_parser.dart';
import '../models/execution_result.dart';

/// Concrete [ExecutionEngine] implementing a Closed-Loop Sense-Plan-Act
/// agentic execution pipeline.
///
/// Execution paths (in priority order):
///  1. **Agentic path**: Compiles the ability into a Semantic Skill Specification
///     via [LocalWorkflowParser.compileSessionToAbility], then sends it to the
///     native `executeSkillSpec` handler which drives per-step Sense-Plan-Act.
///  2. **Legacy path**: Falls back to raw `replayActions` if no spec can be built.
///
/// Per-step results are streamed via [executeWithProgress].
class LocalExecutionEngine implements ExecutionEngine {
  static const _uuid = Uuid();
  static const _platform = MethodChannel('com.apprenticeai/execution');
  final LocalWorkflowParser _workflowParser = LocalWorkflowParser();
  bool _isExecuting = false;

  @override
  bool get isExecuting => _isExecuting;

  @override
  Future<ExecutionResult> execute(Ability ability) async {
    _isExecuting = true;
    final startTime = DateTime.now();

    try {
      // Check accessibility service
      final serviceEnabled =
          await _platform.invokeMethod<bool>('isServiceEnabled') ?? false;

      if (!serviceEnabled) {
        _isExecuting = false;
        return ExecutionResult(
          abilityId: ability.id,
          executedAt: startTime,
          duration: DateTime.now().difference(startTime),
          status: ExecutionStatus.failed,
          errorMessage:
              'Accessibility Service is not enabled. Go to Settings to enable it.',
          stepResults: [],
        );
      }

      final rawEvents = ability.rawEventsJson;
      if (rawEvents == '[]' || rawEvents.isEmpty) {
        _isExecuting = false;
        return ExecutionResult(
          abilityId: ability.id,
          executedAt: startTime,
          duration: DateTime.now().difference(startTime),
          status: ExecutionStatus.failed,
          errorMessage: 'No recorded actions to replay for this ability.',
          stepResults: [],
        );
      }

      // Try the agentic path first
      final agenticResult = await _executeAgentic(ability, startTime);
      if (agenticResult != null) {
        _isExecuting = false;
        return agenticResult;
      }

      // Fall back to legacy replay
      final legacyResult = await _executeLegacy(ability, startTime);
      _isExecuting = false;
      return legacyResult;
    } catch (e) {
      _isExecuting = false;
      return ExecutionResult(
        abilityId: ability.id,
        executedAt: startTime,
        duration: DateTime.now().difference(startTime),
        status: ExecutionStatus.failed,
        errorMessage: 'Execution error: $e',
        stepResults: [],
      );
    }
  }

  @override
  Stream<ExecutionProgress> executeWithProgress(Ability ability) async* {
    _isExecuting = true;
    final startTime = DateTime.now();

    // Check service
    final serviceEnabled =
        await _platform.invokeMethod<bool>('isServiceEnabled') ?? false;

    if (!serviceEnabled) {
      yield const ExecutionProgress(
        currentStep: 0,
        totalSteps: 1,
        stepDescription: 'Accessibility Service is not enabled',
        stepSucceeded: false,
      );
      _isExecuting = false;
      return;
    }

    final rawEvents = ability.rawEventsJson;
    if (rawEvents == '[]' || rawEvents.isEmpty) {
      yield const ExecutionProgress(
        currentStep: 0,
        totalSteps: 1,
        stepDescription: 'No recorded actions to replay',
        stepSucceeded: false,
      );
      _isExecuting = false;
      return;
    }

    // A taught ability has an immutable plan. Older abilities are compiled
    // deterministically from their recorded event stream, never by asking the
    // LLM to generate a new sequence while the user waits.
    final specJson = _executionSpecFor(ability);

    if (specJson.isNotEmpty) {
      // ── Agentic execution with per-step streaming ──
      yield const ExecutionProgress(
        currentStep: 0,
        totalSteps: 1,
        stepDescription: 'Compiling skill specification...',
        stepSucceeded: true,
      );

      // Parse the spec to get total step count
      int totalSteps = 1;
      try {
        final spec = jsonDecode(specJson) as Map<String, dynamic>;
        final steps = spec['executionSteps'] as List<dynamic>? ?? [];
        totalSteps = steps.length;
      } catch (_) {}

      yield ExecutionProgress(
        currentStep: 0,
        totalSteps: totalSteps,
        stepDescription: 'Starting Sense-Plan-Act execution...',
        stepSucceeded: true,
      );

      try {
        final resultJson = await _platform.invokeMethod<String>(
          'executeSkillSpec',
          {'specJson': specJson},
        );

        if (resultJson != null) {
          final result = jsonDecode(resultJson) as Map<String, dynamic>;
          final stepResults = result['stepResults'] as List<dynamic>? ?? [];

          for (int i = 0; i < stepResults.length; i++) {
            final step = stepResults[i] as Map<String, dynamic>;
            yield ExecutionProgress(
              currentStep: i + 1,
              totalSteps: stepResults.length,
              stepDescription: step['description'] as String? ?? 'Step ${i + 1}',
              stepSucceeded: step['success'] as bool? ?? false,
            );
          }

          final overallSuccess = result['success'] as bool? ?? false;
          yield ExecutionProgress(
            currentStep: stepResults.length,
            totalSteps: stepResults.length,
            stepDescription: overallSuccess
                ? 'All steps completed successfully'
                : 'Execution completed with errors',
            stepSucceeded: overallSuccess,
          );
        }
      } on PlatformException catch (e) {
        yield ExecutionProgress(
          currentStep: 0,
          totalSteps: totalSteps,
          stepDescription: 'Execution failed: ${e.message}',
          stepSucceeded: false,
        );
      }
    } else {
      // ── Legacy fallback ──
      yield const ExecutionProgress(
        currentStep: 0,
        totalSteps: 1,
        stepDescription: 'Starting legacy replay...',
        stepSucceeded: true,
      );

      final result = await _executeLegacy(ability, startTime);

      yield ExecutionProgress(
        currentStep: 1,
        totalSteps: 1,
        stepDescription: result.status == ExecutionStatus.success
            ? 'Replay completed successfully'
            : result.errorMessage ?? 'Replay failed',
        stepSucceeded: result.status == ExecutionStatus.success,
      );
    }

    _isExecuting = false;
  }

  @override
  Future<void> cancel(String executionId) async {
    _isExecuting = false;
    // Native side checks isReplaying flag
  }

  // ────────────────────────────────────────────────────────
  //  Agentic Execution Path
  // ────────────────────────────────────────────────────────

  /// Attempt to execute via the Sense-Plan-Act agentic engine.
  /// Returns null if a skill spec couldn't be compiled.
  Future<ExecutionResult?> _executeAgentic(
    Ability ability,
    DateTime startTime,
  ) async {
    try {
      final specJson = _executionSpecFor(ability);
      if (specJson.isEmpty) return null;

      // Send to native agentic executor
      final resultJson = await _platform.invokeMethod<String>(
        'executeSkillSpec',
        {'specJson': specJson},
      );

      if (resultJson == null) return null;

      final result = jsonDecode(resultJson) as Map<String, dynamic>;
      final overallSuccess = result['success'] as bool? ?? false;
      final stepResultsJson = result['stepResults'] as List<dynamic>? ?? [];

      final stepResults = stepResultsJson.map((s) {
        final step = s as Map<String, dynamic>;
        return StepResult(
          stepId: _uuid.v4(),
          succeeded: step['success'] as bool? ?? false,
          duration: Duration.zero, // Native doesn't report per-step timing
          output: step['description'] as String?,
          error: step['errorReason'] as String?,
        );
      }).toList();

      // Determine execution status
      final failedSteps = stepResults.where((s) => !s.succeeded).length;
      ExecutionStatus status;
      if (failedSteps == 0) {
        status = ExecutionStatus.success;
      } else if (failedSteps < stepResults.length) {
        status = ExecutionStatus.partialSuccess;
      } else {
        status = ExecutionStatus.failed;
      }

      return ExecutionResult(
        abilityId: ability.id,
        executedAt: startTime,
        duration: DateTime.now().difference(startTime),
        status: status,
        errorMessage: overallSuccess
            ? null
            : '$failedSteps of ${stepResults.length} steps failed',
        stepResults: stepResults,
      );
    } on PlatformException catch (_) {
      return null; // Service not running or other platform error
    } catch (_) {
      return null; // Compilation or parsing error — fall back to legacy
    }
  }

  // ────────────────────────────────────────────────────────
  /// Return the plan saved with the ability. Abilities created before the
  /// persisted-plan field are deterministically migrated in memory from their
  /// raw event stream, preserving the original action order.
  String _executionSpecFor(Ability ability) {
    final stored = ability.executionSpecJson;
    if (stored.isNotEmpty) {
      try {
        final parsed = jsonDecode(stored) as Map<String, dynamic>;
        if (parsed['executionSteps'] is List) return stored;
      } catch (_) {
        // Rebuild malformed legacy data below.
      }
    }

    final events = jsonDecode(ability.rawEventsJson) as List<dynamic>;
    final eventMaps = events
        .map((event) => Map<String, dynamic>.from(event as Map))
        .toList();
    return _workflowParser.compileWithoutLlmFallback(ability.name, eventMaps);
  }

  //  Legacy Execution Path
  // ────────────────────────────────────────────────────────

  /// Execute via the original replayActions pipeline.
  Future<ExecutionResult> _executeLegacy(
    Ability ability,
    DateTime startTime,
  ) async {
    try {
      final success = await _platform.invokeMethod<bool>(
        'replayActions',
        {'events': ability.rawEventsJson},
      );

      return ExecutionResult(
        abilityId: ability.id,
        executedAt: startTime,
        duration: DateTime.now().difference(startTime),
        status:
            success == true ? ExecutionStatus.success : ExecutionStatus.failed,
        errorMessage: success != true
            ? 'Replay failed — AccessibilityService may have disconnected'
            : null,
        stepResults: [
          StepResult(
            stepId: _uuid.v4(),
            succeeded: success == true,
            duration: DateTime.now().difference(startTime),
            output: success == true
                ? 'All recorded actions replayed successfully'
                : 'Replay encountered an error',
          ),
        ],
      );
    } catch (e) {
      return ExecutionResult(
        abilityId: ability.id,
        executedAt: startTime,
        duration: DateTime.now().difference(startTime),
        status: ExecutionStatus.failed,
        errorMessage: 'Legacy replay error: $e',
        stepResults: [],
      );
    }
  }
}
