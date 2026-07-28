import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/widgets/glass_container.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../core/widgets/confidence_ring.dart';
import '../../../abilities/providers/abilities_providers.dart';

/// Horizontally scrollable list of recently used abilities.
class RecentAbilitiesSection extends ConsumerWidget {
  const RecentAbilitiesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final abilities = ref.watch(recentAbilitiesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Recent Abilities',
          actionLabel: abilities.isNotEmpty ? 'See All' : null,
          onAction: () => context.go('/abilities'),
        ),
        const SizedBox(height: AppSpacing.md),
        if (abilities.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pagePadding,
            ),
            child: GlassContainer(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  const Icon(
                    Icons.school_outlined,
                    color: AppColors.textTertiary,
                    size: 24,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'No abilities learned yet. Tap "Teach New Ability" above to record your first one.',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          SizedBox(
            height: 140,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.pagePadding,
              ),
              itemCount: abilities.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(width: AppSpacing.md),
              itemBuilder: (context, index) {
                final ability = abilities[index];
                return _AbilityTile(
                  icon: ability.icon,
                  name: ability.name,
                  confidence: ability.confidence,
                  onTap: () => context.go('/abilities'),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _AbilityTile extends StatelessWidget {
  final IconData icon;
  final String name;
  final double confidence;
  final VoidCallback onTap;

  const _AbilityTile({
    required this.icon,
    required this.name,
    required this.confidence,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassContainer(
        width: 130,
        padding: const EdgeInsets.all(AppSpacing.base),
        borderRadius: AppRadius.borderLg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConfidenceRing(
              confidence: confidence,
              size: 40,
              strokeWidth: 2.5,
              child: Icon(
                icon,
                size: 18,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              name,
              style: AppTypography.labelLarge,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              '${(confidence * 100).toInt()}% confident',
              style: AppTypography.labelSmall.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
