

/// The result of executing an Ability.
class ExecutionResult {
  final String abilityId;
  final DateTime executedAt;
  final Duration duration;
  final ExecutionStatus status;
  final List<StepResult> stepResults;
  final String? errorMessage;

  const ExecutionResult({
    required this.abilityId,
    required this.executedAt,
    required this.duration,
    required this.status,
    this.stepResults = const [],
    this.errorMessage,
  });
}

enum ExecutionStatus {
  success,
  partialSuccess,
  failed,
  cancelled,
}

/// Result of a single step during execution.
class StepResult {
  final String stepId;
  final bool succeeded;
  final Duration duration;
  final String? output;
  final String? error;

  const StepResult({
    required this.stepId,
    required this.succeeded,
    required this.duration,
    this.output,
    this.error,
  });
}
