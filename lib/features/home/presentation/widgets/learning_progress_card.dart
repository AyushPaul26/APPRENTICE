import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/glass_container.dart';
import '../../../abilities/providers/abilities_providers.dart';

/// A glass card showing overall learning progress statistics wired to real state.
class LearningProgressCard extends ConsumerWidget {
  const LearningProgressCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final abilities = ref.watch(abilitiesProvider);

    final abilitiesCount = abilities.length;
    final totalRuns = abilities.fold<int>(0, (sum, a) => sum + a.runCount);
    final avgConfidence = abilities.isEmpty
        ? 0.0
        : abilities.fold<double>(0.0, (sum, a) => sum + a.confidence) / abilities.length;

    final confidencePercent = (avgConfidence * 100).toInt();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pagePadding),
      child: GlassContainer(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.accentMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.insights_rounded,
                    color: AppColors.accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Text(
                  'Learning Progress',
                  style: AppTypography.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            // Progress bar
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(4)),
              child: LinearProgressIndicator(
                value: abilities.isEmpty ? 0.0 : avgConfidence,
                backgroundColor: AppColors.glassFill,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.accent,
                ),
                minHeight: 6,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _StatItem(label: 'Abilities', value: '$abilitiesCount'),
                _StatItem(label: 'Total Runs', value: '$totalRuns'),
                _StatItem(
                  label: 'Avg Confidence',
                  value: abilities.isEmpty ? '0%' : '$confidencePercent%',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;

  const _StatItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: AppTypography.headlineMedium.copyWith(
            color: AppColors.accent,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: AppTypography.labelSmall,
        ),
      ],
    );
  }
}
