import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../abilities/providers/abilities_providers.dart';

/// Home screen providers — all derived from the global abilities state.

/// Total number of ability runs across all abilities.
final totalRunsProvider = Provider<int>((ref) {
  final abilities = ref.watch(abilitiesProvider);
  return abilities.fold<int>(0, (sum, a) => sum + a.runCount);
});

/// Estimated time saved in hours (2 minutes saved per run).
final timeSavedProvider = Provider<double>((ref) {
  final totalRuns = ref.watch(totalRunsProvider);
  return (totalRuns * 2) / 60.0; // 2 minutes per run → hours.
});

/// Average confidence across all abilities.
final averageConfidenceProvider = Provider<double>((ref) {
  final abilities = ref.watch(abilitiesProvider);
  if (abilities.isEmpty) return 0.0;
  final totalConfidence =
      abilities.fold<double>(0, (sum, a) => sum + a.confidence);
  return totalConfidence / abilities.length;
});

/// Greeting text based on time of day.
final greetingProvider = Provider<String>((ref) {
  final hour = DateTime.now().hour;
  if (hour < 12) return 'Good Morning';
  if (hour < 17) return 'Good Afternoon';
  return 'Good Evening';
});

/// Activity feed entries.
final activityFeedProvider = Provider<List<ActivityEntry>>((ref) {
  final abilities = ref.watch(abilitiesProvider);
  final entries = <ActivityEntry>[];

  for (final ability in abilities) {
    if (ability.lastRunAt != null) {
      entries.add(ActivityEntry(
        title: '${ability.name} executed',
        subtitle: '${ability.runCount} total runs',
        timestamp: ability.lastRunAt!,
        type: ActivityType.run,
      ));
    }
    entries.add(ActivityEntry(
      title: '${ability.name} learned',
      subtitle: '${(ability.confidence * 100).toInt()}% confidence',
      timestamp: ability.createdAt,
      type: ActivityType.learned,
    ));
  }

  entries.sort((a, b) => b.timestamp.compareTo(a.timestamp));
  return entries.take(8).toList();
});

/// A single entry in the activity feed.
class ActivityEntry {
  final String title;
  final String subtitle;
  final DateTime timestamp;
  final ActivityType type;

  const ActivityEntry({
    required this.title,
    required this.subtitle,
    required this.timestamp,
    required this.type,
  });
}

enum ActivityType { run, learned, refined }
