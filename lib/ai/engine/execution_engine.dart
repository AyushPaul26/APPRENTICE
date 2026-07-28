import '../../features/abilities/domain/models/ability.dart';
import '../models/execution_result.dart';

/// Replays a learned Ability by executing its workflow steps.
///
/// Handles step-by-step execution with real-time feedback,
/// error recovery, and user override support.
abstract class ExecutionEngine {
  /// Execute an ability and return the result.
  Future<ExecutionResult> execute(Ability ability);

  /// Execute with real-time step callbacks.
  Stream<ExecutionProgress> executeWithProgress(Ability ability);

  /// Cancel a running execution.
  Future<void> cancel(String executionId);

  /// Check if an execution is currently running.
  bool get isExecuting;
}

/// Progress update during execution.
class ExecutionProgress {
  final int currentStep;
  final int totalSteps;
  final String stepDescription;
  final bool stepSucceeded;

  const ExecutionProgress({
    required this.currentStep,
    required this.totalSteps,
    required this.stepDescription,
    required this.stepSucceeded,
  });

  double get progress => totalSteps > 0 ? currentStep / totalSteps : 0;
}
