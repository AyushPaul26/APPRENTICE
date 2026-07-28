/// Persistent memory for learned skills and parameters.
///
/// Stores patterns, user preferences, and contextual knowledge
/// that the apprentice accumulates over time, allowing
/// abilities to evolve and adapt.
abstract class SkillMemory {
  /// Store a key-value memory associated with an ability.
  Future<void> remember({
    required String abilityId,
    required String key,
    required dynamic value,
  });

  /// Recall a specific memory.
  Future<dynamic> recall({
    required String abilityId,
    required String key,
  });

  /// Retrieve all memories for an ability.
  Future<Map<String, dynamic>> recallAll(String abilityId);

  /// Forget a specific memory.
  Future<void> forget({
    required String abilityId,
    required String key,
  });

  /// Clear all memories for an ability.
  Future<void> forgetAll(String abilityId);
}
