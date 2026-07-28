import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../abilities/providers/abilities_providers.dart';
import '../../../features/home/providers/home_providers.dart';

/// Profile screen providers — user stats derived from abilities.

/// User display name.
final userNameProvider = StateProvider<String>((ref) => 'Apprentice User');

/// Total abilities count.
final profileAbilityCountProvider = Provider<int>((ref) {
  return ref.watch(abilitiesCountProvider);
});

/// Total runs from home providers.
final profileTotalRunsProvider = Provider<int>((ref) {
  return ref.watch(totalRunsProvider);
});

/// Time saved from home providers.
final profileTimeSavedProvider = Provider<double>((ref) {
  return ref.watch(timeSavedProvider);
});
