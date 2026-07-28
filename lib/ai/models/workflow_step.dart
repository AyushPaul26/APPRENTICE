/// A single step in a workflow that was taught.
class WorkflowStep {
  final String id;
  final int order;
  final StepType type;
  final String description;
  final String? appPackage;
  final Map<String, dynamic> parameters;
  final Duration? estimatedDuration;

  /// Raw coordinates from AccessibilityService for replay.
  final double? x;
  final double? y;
  final String? contentDescription;
  final String? viewId;

  const WorkflowStep({
    required this.id,
    required this.order,
    required this.type,
    required this.description,
    this.appPackage,
    this.parameters = const {},
    this.estimatedDuration,
    this.x,
    this.y,
    this.contentDescription,
    this.viewId,
  });
}

enum StepType {
  appLaunch,
  tap,
  longPress,
  type,
  scroll,
  swipe,
  wait,
  assertion,
  contextExtract,
  decision,
}
