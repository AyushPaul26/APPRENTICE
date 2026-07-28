import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../ai/providers/ai_providers.dart';
import '../domain/models/ability.dart';

/// StateNotifier that manages the live list of abilities.
///
/// Connected to [AbilityEngine] for persistence. All mutations
/// go through this notifier so the UI stays in sync.
class AbilitiesNotifier extends StateNotifier<List<Ability>> {
  final Ref _ref;

  AbilitiesNotifier(this._ref) : super([]) {
    _loadAbilities();
  }

  Future<void> _loadAbilities() async {
    final engine = _ref.read(abilityEngineProvider);
    final stored = await engine.getAll();
    state = stored;
  }

  /// Add a newly created ability to the list and persist to disk.
  Future<void> addAbility(Ability ability) async {
    final engine = _ref.read(abilityEngineProvider);
    state = [...state, ability];
    final stored = await engine.getAll();
    if (!stored.any((a) => a.id == ability.id)) {
      stored.add(ability);
      await _persistAll(stored);
    }
  }

  /// Update an existing ability (e.g., after running or refining).
  Future<void> updateAbility(Ability updated) async {
    state = [
      for (final a in state)
        if (a.id == updated.id) updated else a,
    ];
    final engine = _ref.read(abilityEngineProvider);
    final stored = await engine.getAll();
    final index = stored.indexWhere((a) => a.id == updated.id);
    if (index >= 0) {
      stored[index] = updated;
    } else {
      stored.add(updated);
    }
    await _persistAll(stored);
  }

  /// Delete an ability by ID.
  Future<void> deleteAbility(String id) async {
    final engine = _ref.read(abilityEngineProvider);
    await engine.delete(id);
    state = state.where((a) => a.id != id).toList();
  }

  /// Mark an ability as running, then restore to ready.
  Future<void> markRun(String id) async {
    final index = state.indexWhere((a) => a.id == id);
    if (index < 0) return;

    final ability = state[index];
    final updated = ability.copyWith(
      runCount: ability.runCount + 1,
      lastRunAt: DateTime.now(),
      status: AbilityStatus.ready,
    );
    await updateAbility(updated);
  }

  Future<void> _persistAll(List<Ability> list) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = list.map((a) => jsonEncode({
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
    })).toList();
    await prefs.setStringList('apprentice_abilities', raw);
  }
}

/// The global abilities state provider.
final abilitiesProvider =
    StateNotifierProvider<AbilitiesNotifier, List<Ability>>((ref) {
  return AbilitiesNotifier(ref);
});

/// Recently used abilities (for Home screen).
final recentAbilitiesProvider = Provider<List<Ability>>((ref) {
  final all = ref.watch(abilitiesProvider);
  final sorted = [...all]..sort((a, b) {
      final aTime = a.lastRunAt ?? a.createdAt;
      final bTime = b.lastRunAt ?? b.createdAt;
      return bTime.compareTo(aTime);
    });
  return sorted.take(4).toList();
});

/// Total abilities count.
final abilitiesCountProvider = Provider<int>((ref) {
  return ref.watch(abilitiesProvider).length;
});
