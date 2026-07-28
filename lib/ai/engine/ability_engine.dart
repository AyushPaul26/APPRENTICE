import '../../features/abilities/domain/models/ability.dart';
import '../models/teaching_session.dart';

/// Manages the lifecycle of Abilities — creation, update, deletion.
///
/// Converts parsed teaching sessions into storable, runnable Abilities.
abstract class AbilityEngine {
  /// Create an Ability from a completed teaching session.
  Future<Ability> createFromSession(TeachingSession session);

  /// Update an existing Ability with new learning.
  Future<Ability> refine(Ability ability, TeachingSession session);

  /// Retrieve all stored abilities.
  Future<List<Ability>> getAll();

  /// Find abilities similar to a natural language query.
  Future<List<Ability>> search(String query);

  /// Delete an ability permanently.
  Future<void> delete(String abilityId);
}
