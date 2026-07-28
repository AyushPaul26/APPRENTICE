import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../features/abilities/domain/models/ability.dart';
import '../engine/ability_engine.dart';
import '../engine/embedding_engine.dart';
import '../models/teaching_session.dart';

/// Concrete [AbilityEngine] that manages ability lifecycle.
///
/// Persists abilities in SharedPreferences as JSON and uses
/// the [EmbeddingEngine] for semantic search.
class LocalAbilityEngine implements AbilityEngine {
  static const _uuid = Uuid();
  static const _storageKey = 'apprentice_abilities';
  final EmbeddingEngine _embeddings;

  LocalAbilityEngine({required EmbeddingEngine embeddingEngine})
      : _embeddings = embeddingEngine;

  @override
  Future<Ability> createFromSession(TeachingSession session) async {
    final name = _inferName(session);
    final description = _inferDescription(session);
    final icon = _inferIcon(session);
    final tags = _inferTags(session);

    final ability = Ability(
      id: _uuid.v4(),
      name: name,
      description: description,
      icon: icon,
      confidence: session.parseConfidence ?? 0.85,
      createdAt: DateTime.now(),
      runCount: 0,
      tags: tags,
      status: AbilityStatus.ready,
    );

    // Persist the ability.
    final all = await getAll();
    all.add(ability);
    await saveAll(all);

    return ability;
  }

  /// Save a given ability directly to disk.
  Future<void> saveAbility(Ability ability) async {
    final all = await getAll();
    final index = all.indexWhere((a) => a.id == ability.id);
    if (index >= 0) {
      all[index] = ability;
    } else {
      all.add(ability);
    }
    await saveAll(all);
  }

  /// Save full list of abilities to disk.
  Future<void> saveAll(List<Ability> abilities) async {
    await _saveAll(abilities);
  }

  @override
  Future<Ability> refine(Ability ability, TeachingSession session) async {
    // Increase confidence with each refinement.
    final newConfidence =
        (ability.confidence + 0.05).clamp(0.0, 1.0);

    final refined = ability.copyWith(
      confidence: newConfidence,
      status: AbilityStatus.ready,
    );

    final all = await getAll();
    final index = all.indexWhere((a) => a.id == ability.id);
    if (index >= 0) {
      all[index] = refined;
      await _saveAll(all);
    }

    return refined;
  }

  @override
  Future<List<Ability>> getAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_storageKey) ?? [];

    return raw.map((json) {
      final map = jsonDecode(json) as Map<String, dynamic>;
      return _fromJson(map);
    }).toList();
  }

  @override
  Future<List<Ability>> search(String query) async {
    final all = await getAll();
    if (all.isEmpty) return [];

    final corpus = all.map((a) => '${a.name} ${a.description}').toList();
    final results = await _embeddings.findSimilar(
      query: query,
      corpus: corpus,
      topK: 5,
    );

    return results
        .where((r) => r.score > 0.1)
        .map((r) => all[r.index])
        .toList();
  }

  @override
  Future<void> delete(String abilityId) async {
    final all = await getAll();
    all.removeWhere((a) => a.id == abilityId);
    await _saveAll(all);
  }

  // ── Persistence ──────────────────────────────────────

  Future<void> _saveAll(List<Ability> abilities) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = abilities.map((a) => jsonEncode(_toJson(a))).toList();
    await prefs.setStringList(_storageKey, raw);
  }

  Map<String, dynamic> _toJson(Ability a) => {
        'id': a.id,
        'name': a.name,
        'description': a.description,
        'iconCodePoint': a.icon.codePoint,
        'confidence': a.confidence,
        'createdAt': a.createdAt.toIso8601String(),
        'lastRunAt': a.lastRunAt?.toIso8601String(),
        'runCount': a.runCount,
        'tags': a.tags,
        'status': a.status.index,
        'rawEventsJson': a.rawEventsJson,
        'executionSpecJson': a.executionSpecJson,
      };

  Ability _fromJson(Map<String, dynamic> map) => Ability(
        id: map['id'] as String,
        name: map['name'] as String,
        description: map['description'] as String,
        icon: IconData(
          map['iconCodePoint'] as int,
          fontFamily: 'MaterialIcons',
        ),
        confidence: (map['confidence'] as num).toDouble(),
        createdAt: DateTime.parse(map['createdAt'] as String),
        lastRunAt: map['lastRunAt'] != null
            ? DateTime.parse(map['lastRunAt'] as String)
            : null,
        runCount: map['runCount'] as int? ?? 0,
        tags: List<String>.from(map['tags'] ?? []),
        status: AbilityStatus.values[map['status'] as int? ?? 0],
        rawEventsJson: map['rawEventsJson'] as String? ?? '[]',
        executionSpecJson: map['executionSpecJson'] as String? ?? '',
      );

  // ── Inference Helpers ────────────────────────────────

  String _inferName(TeachingSession session) {
    final intent = (session.userIntent ?? session.voiceTranscript ?? '')
        .toLowerCase()
        .trim();
    if (intent.contains('delete') || intent.contains('gallery') || intent.contains('photo') || intent.contains('picture')) {
      return 'Delete Recent Photo';
    }
    if (intent.contains('coffee') || intent.contains('order')) {
      return 'Order Coffee';
    }
    if (intent.contains('flight') || intent.contains('check-in')) {
      return 'Flight Check-in';
    }
    if (intent.contains('message') || intent.contains('send')) {
      return 'Send Message';
    }
    if (intent.contains('alarm') || intent.contains('timer')) {
      return 'Set Alarm';
    }
    if (intent.isNotEmpty && intent.length <= 30) {
      // Capitalize first letter.
      return intent[0].toUpperCase() + intent.substring(1);
    }
    return 'Taught Ability ${DateTime.now().millisecondsSinceEpoch % 1000}';
  }

  String _inferDescription(TeachingSession session) {
    final stepCount = session.steps.length;
    final intent = session.userIntent ?? 'a workflow';
    if (stepCount > 0) {
      return 'google/gemma-4-E2B-it performs "$intent" in $stepCount automated steps.';
    }
    return 'google/gemma-4-E2B-it automates the "$intent" workflow.';
  }

  IconData _inferIcon(TeachingSession session) {
    final intent = (session.userIntent ?? '').toLowerCase();
    if (intent.contains('delete') || intent.contains('gallery') || intent.contains('photo')) {
      return Icons.delete_outline_rounded;
    }
    if (intent.contains('coffee') || intent.contains('food')) {
      return Icons.local_cafe_rounded;
    }
    if (intent.contains('flight') || intent.contains('travel')) {
      return Icons.flight_takeoff_rounded;
    }
    if (intent.contains('message') || intent.contains('chat')) {
      return Icons.chat_rounded;
    }
    if (intent.contains('email') || intent.contains('mail')) {
      return Icons.email_rounded;
    }
    if (intent.contains('music') || intent.contains('play')) {
      return Icons.music_note_rounded;
    }
    return Icons.auto_awesome_rounded;
  }

  List<String> _inferTags(TeachingSession session) {
    final intent = (session.userIntent ?? '').toLowerCase();
    final tags = <String>[];

    if (intent.contains('delete') || intent.contains('gallery') || intent.contains('photo')) {
      tags.add('Gallery');
      tags.add('Media');
    }
    if (intent.contains('daily') || intent.contains('every')) {
      tags.add('Daily');
    }
    if (intent.contains('work') || intent.contains('office')) {
      tags.add('Work');
    }
    if (intent.contains('food') || intent.contains('coffee') ||
        intent.contains('order')) {
      tags.add('Food');
    }
    if (intent.contains('travel') || intent.contains('flight')) {
      tags.add('Travel');
    }
    if (intent.contains('message') || intent.contains('send') ||
        intent.contains('email')) {
      tags.add('Communication');
    }

    if (tags.isEmpty) tags.add('Custom');
    return tags;
  }
}
