import 'package:flutter/material.dart';

/// Represents a learned workflow that the phone can replay.
///
/// An Ability is the core unit of knowledge in Apprentice AI.
/// It is created from a teaching session and can be executed,
/// edited, and evolved over time.
class Ability {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final double confidence; // 0.0 to 1.0
  final DateTime createdAt;
  final DateTime? lastRunAt;
  final int runCount;
  final List<String> tags;
  final AbilityStatus status;

  /// Raw accessibility events JSON for replay by the AccessibilityService.
  final String rawEventsJson;

  /// Immutable execution plan compiled when the ability is taught.
  ///
  /// Raw events are the audit trail; this is the stable instruction stream
  /// used at run time. Re-compiling during every run makes an ability
  /// non-deterministic when an LLM interprets a demonstration differently.
  final String executionSpecJson;

  const Ability({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.confidence,
    required this.createdAt,
    this.lastRunAt,
    this.runCount = 0,
    this.tags = const [],
    this.status = AbilityStatus.ready,
    this.rawEventsJson = '[]',
    this.executionSpecJson = '',
  });

  Ability copyWith({
    String? name,
    String? description,
    IconData? icon,
    double? confidence,
    DateTime? lastRunAt,
    int? runCount,
    List<String>? tags,
    AbilityStatus? status,
    String? rawEventsJson,
    String? executionSpecJson,
  }) {
    return Ability(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      icon: icon ?? this.icon,
      confidence: confidence ?? this.confidence,
      createdAt: createdAt,
      lastRunAt: lastRunAt ?? this.lastRunAt,
      runCount: runCount ?? this.runCount,
      tags: tags ?? this.tags,
      status: status ?? this.status,
      rawEventsJson: rawEventsJson ?? this.rawEventsJson,
      executionSpecJson: executionSpecJson ?? this.executionSpecJson,
    );
  }
}

enum AbilityStatus {
  ready,
  learning,
  running,
  failed,
  archived,
}
