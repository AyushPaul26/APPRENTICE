import 'workflow_step.dart';

/// Represents a teaching session where the user
/// demonstrates a workflow to the apprentice.
class TeachingSession {
  final String id;
  final DateTime startedAt;
  final DateTime? completedAt;
  final String? userIntent;
  final List<WorkflowStep> steps;
  final TeachingSessionStatus status;
  final String? voiceTranscript;
  final double? parseConfidence;

  const TeachingSession({
    required this.id,
    required this.startedAt,
    this.completedAt,
    this.userIntent,
    this.steps = const [],
    this.status = TeachingSessionStatus.idle,
    this.voiceTranscript,
    this.parseConfidence,
  });
}

enum TeachingSessionStatus {
  idle,
  recording,
  processing,
  reviewing,
  completed,
  failed,
}
