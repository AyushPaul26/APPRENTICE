import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../engine/skill_memory.dart';

/// Concrete [SkillMemory] backed by SharedPreferences.
///
/// Stores key-value memories per ability using a namespaced key
/// scheme: `skill_memory:{abilityId}:{key}`.
/// Values are JSON-encoded for type safety.
class LocalSkillMemory implements SkillMemory {
  SharedPreferences? _prefs;

  Future<SharedPreferences> get _store async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  String _makeKey(String abilityId, String key) =>
      'skill_memory:$abilityId:$key';

  @override
  Future<void> remember({
    required String abilityId,
    required String key,
    required dynamic value,
  }) async {
    final prefs = await _store;
    await prefs.setString(_makeKey(abilityId, key), jsonEncode(value));
  }

  @override
  Future<dynamic> recall({
    required String abilityId,
    required String key,
  }) async {
    final prefs = await _store;
    final raw = prefs.getString(_makeKey(abilityId, key));
    if (raw == null) return null;
    return jsonDecode(raw);
  }

  @override
  Future<Map<String, dynamic>> recallAll(String abilityId) async {
    final prefs = await _store;
    final prefix = 'skill_memory:$abilityId:';
    final result = <String, dynamic>{};
    for (final key in prefs.getKeys()) {
      if (key.startsWith(prefix)) {
        final shortKey = key.substring(prefix.length);
        final raw = prefs.getString(key);
        if (raw != null) {
          result[shortKey] = jsonDecode(raw);
        }
      }
    }
    return result;
  }

  @override
  Future<void> forget({
    required String abilityId,
    required String key,
  }) async {
    final prefs = await _store;
    await prefs.remove(_makeKey(abilityId, key));
  }

  @override
  Future<void> forgetAll(String abilityId) async {
    final prefs = await _store;
    final prefix = 'skill_memory:$abilityId:';
    final keysToRemove =
        prefs.getKeys().where((k) => k.startsWith(prefix)).toList();
    for (final key in keysToRemove) {
      await prefs.remove(key);
    }
  }
}
