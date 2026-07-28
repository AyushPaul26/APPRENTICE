import '../models/workflow_step.dart';
import '../models/teaching_session.dart';

/// Converts raw demonstration data into structured workflow steps.
///
/// Takes screen recordings, accessibility events, and voice
/// transcripts and produces an ordered list of WorkflowSteps
/// that represent the user's intent.
abstract class WorkflowParser {
  /// Parse a completed teaching session into workflow steps.
  Future<List<WorkflowStep>> parse(TeachingSession session);

  /// Validate that a parsed workflow is internally consistent.
  Future<bool> validate(List<WorkflowStep> steps);

  /// Optimize a workflow by merging redundant steps.
  Future<List<WorkflowStep>> optimize(List<WorkflowStep> steps);
}
