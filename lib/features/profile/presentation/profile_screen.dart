import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/glass_container.dart';

/// Minimal profile screen showing user identity and stats.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.pagePadding),
        child: Column(
          children: [
            const SizedBox(height: AppSpacing.xxl),
            // Avatar.
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.glassFill,
                border: Border.all(
                  color: AppColors.accent.withOpacity(0.3),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.accent.withOpacity(0.15),
                    blurRadius: 24,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: const Icon(
                Icons.person_rounded,
                size: 40,
                color: AppColors.accent,
              ),
            )
                .animate()
                .fadeIn(duration: 600.ms)
                .scale(begin: const Offset(0.9, 0.9), duration: 600.ms),
            const SizedBox(height: AppSpacing.lg),
            Text('Apprentice User', style: AppTypography.headlineMedium)
                .animate()
                .fadeIn(duration: 500.ms, delay: 100.ms),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Teaching since July 2026',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textTertiary,
              ),
            ).animate().fadeIn(duration: 500.ms, delay: 150.ms),
            const SizedBox(height: AppSpacing.sectionGap),
            // Stats row.
            const Row(
              children: [
                Expanded(
                  child: _StatCard(
                    label: 'Abilities',
                    value: '4',
                    icon: Icons.grid_view_rounded,
                  ),
                ),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _StatCard(
                    label: 'Total Runs',
                    value: '53',
                    icon: Icons.play_circle_outline_rounded,
                  ),
                ),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _StatCard(
                    label: 'Time Saved',
                    value: '2.4h',
                    icon: Icons.schedule_rounded,
                  ),
                ),
              ],
            )
                .animate()
                .fadeIn(duration: 500.ms, delay: 200.ms)
                .slideY(begin: 0.05, end: 0),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.base,
      ),
      child: Column(
        children: [
          Icon(icon, size: 22, color: AppColors.accent),
          const SizedBox(height: AppSpacing.sm),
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
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
