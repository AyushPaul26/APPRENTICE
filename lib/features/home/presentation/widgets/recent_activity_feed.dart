import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/glass_container.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../abilities/providers/abilities_providers.dart';

/// Feed of recent apprentice activity wired to real abilities.
class RecentActivityFeed extends ConsumerWidget {
  const RecentActivityFeed({super.key});

  String _formatTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final abilities = ref.watch(abilitiesProvider);

    // Build real activity entries from abilities
    final activities = <_RealActivity>[];
    for (final a in abilities) {
      if (a.lastRunAt != null) {
        activities.add(_RealActivity(
          icon: Icons.play_circle_fill_rounded,
          title: '"${a.name}" executed',
          subtitle: 'Replayed via AccessibilityService • ${a.runCount} run${a.runCount == 1 ? '' : 's'}',
          time: _formatTime(a.lastRunAt!),
          color: AppColors.success,
          date: a.lastRunAt!,
        ));
      }
      activities.add(_RealActivity(
        icon: Icons.school_rounded,
        title: 'New ability learned',
        subtitle: '"${a.name}" • ${(a.confidence * 100).toInt()}% confidence',
        time: _formatTime(a.createdAt),
        color: AppColors.accent,
        date: a.createdAt,
      ));
    }

    activities.sort((a, b) => b.date.compareTo(a.date));
    final displayList = activities.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Recent Activity'),
        const SizedBox(height: AppSpacing.md),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.pagePadding,
          ),
          child: displayList.isEmpty
              ? GlassContainer(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.history_rounded,
                        color: AppColors.textTertiary,
                        size: 24,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          'No activity logged yet. Taught skills and executions will appear here.',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: List.generate(displayList.length, (index) {
                    final activity = displayList[index];
                    return Padding(
                      padding: EdgeInsets.only(
                        bottom: index < displayList.length - 1
                            ? AppSpacing.md
                            : 0,
                      ),
                      child: _ActivityItem(
                        icon: activity.icon,
                        title: activity.title,
                        subtitle: activity.subtitle,
                        time: activity.time,
                        color: activity.color,
                      ),
                    );
                  }),
                ),
        ),
      ],
    );
  }
}

class _ActivityItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String time;
  final Color color;

  const _ActivityItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.time,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.base,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.titleSmall),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTypography.bodySmall),
              ],
            ),
          ),
          Text(
            time,
            style: AppTypography.labelSmall.copyWith(
              color: AppColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _RealActivity {
  final IconData icon;
  final String title;
  final String subtitle;
  final String time;
  final Color color;
  final DateTime date;

  const _RealActivity({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.time,
    required this.color,
    required this.date,
  });
}
