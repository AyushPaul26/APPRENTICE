import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';

/// Visual timeline showing teaching session steps.
///
/// Each node represents a captured workflow step.
/// Renders as a vertical timeline with connected dots.
class TeachingTimeline extends StatelessWidget {
  final List<TimelineStep> steps;

  const TeachingTimeline({super.key, required this.steps});

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.pagePadding,
          vertical: AppSpacing.xxl,
        ),
        child: Center(
          child: Column(
            children: [
              const Icon(
                Icons.timeline_rounded,
                size: 40,
                color: AppColors.textTertiary,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Steps will appear here as you teach',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textTertiary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.pagePadding,
      ),
      child: Column(
        children: List.generate(steps.length, (index) {
          final step = steps[index];
          final isLast = index == steps.length - 1;
          return _TimelineNode(step: step, isLast: isLast);
        }),
      ),
    );
  }
}

class _TimelineNode extends StatelessWidget {
  final TimelineStep step;
  final bool isLast;

  const _TimelineNode({required this.step, required this.isLast});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline rail.
          SizedBox(
            width: 32,
            child: Column(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: step.isCompleted
                        ? AppColors.accent
                        : AppColors.glassFill,
                    border: Border.all(
                      color: step.isCompleted
                          ? AppColors.accent
                          : AppColors.glassBorder,
                      width: 1.5,
                    ),
                    boxShadow: step.isCompleted
                        ? [
                            BoxShadow(
                              color: AppColors.accent.withOpacity(0.3),
                              blurRadius: 8,
                            ),
                          ]
                        : null,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1,
                      color: AppColors.glassBorder,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          // Step content.
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.title,
                    style: AppTypography.titleSmall.copyWith(
                      color: step.isCompleted
                          ? AppColors.textPrimary
                          : AppColors.textTertiary,
                    ),
                  ),
                  if (step.description != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      step.description!,
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Data class for a timeline step.
class TimelineStep {
  final String title;
  final String? description;
  final bool isCompleted;

  const TimelineStep({
    required this.title,
    this.description,
    this.isCompleted = false,
  });
}
