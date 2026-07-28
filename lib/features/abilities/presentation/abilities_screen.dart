import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/widgets/glass_container.dart';
import '../../../core/widgets/glass_icon_button.dart';
import '../../../core/widgets/confidence_ring.dart';
import '../../../ai/providers/ai_providers.dart';
import '../../../ai/engine/execution_engine.dart';
import '../domain/models/ability.dart';
import '../providers/abilities_providers.dart';

/// Currently executing ability (null when idle).
final _executingAbilityProvider = StateProvider<Ability?>((ref) => null);

/// Real-time execution progress stream.
final _executionProgressProvider =
    StateProvider<ExecutionProgress?>((ref) => null);

/// Whether execution is currently in progress.
final _isExecutingProvider = StateProvider<bool>((ref) => false);

/// The abilities screen — a live gallery of learned workflows.
///
/// Reads from [abilitiesProvider] for dynamic data.
/// Run/Delete actions are wired to real engine calls.
/// Displays a non-blocking floating overlay during execution.
class AbilitiesScreen extends ConsumerWidget {
  const AbilitiesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final abilities = ref.watch(abilitiesProvider);
    final isExecuting = ref.watch(_isExecutingProvider);
    final executingAbility = ref.watch(_executingAbilityProvider);
    final progress = ref.watch(_executionProgressProvider);

    return Stack(
      children: [
        // ── Main content ──
        SafeArea(
          bottom: false,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pagePadding,
                    AppSpacing.xl,
                    AppSpacing.pagePadding,
                    AppSpacing.xl,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Abilities', style: AppTypography.displayMedium),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.accentMuted,
                          borderRadius: AppRadius.borderFull,
                        ),
                        child: Text(
                          '${abilities.length} learned',
                          style: AppTypography.labelSmall.copyWith(
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ).animate().fadeIn(duration: 500.ms),
                ),
              ),
              if (abilities.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.school_outlined,
                          size: 64,
                          color: AppColors.textTertiary.withOpacity(0.5),
                        ),
                        const SizedBox(height: AppSpacing.base),
                        Text(
                          'No abilities yet',
                          style: AppTypography.titleMedium.copyWith(
                            color: AppColors.textTertiary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Go to Teach Mode to create your first one!',
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.pagePadding,
                  ),
                  sliver: SliverList.separated(
                    itemCount: abilities.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (context, index) {
                      final ability = abilities[index];
                      final isThisRunning =
                          isExecuting && executingAbility?.id == ability.id;
                      return _AbilityListCard(
                        ability: ability,
                        isRunning: isThisRunning,
                        onRun: isExecuting
                            ? null
                            : () => _runAbility(ref, ability, context),
                        onDelete: isExecuting
                            ? null
                            : () => ref
                                .read(abilitiesProvider.notifier)
                                .deleteAbility(ability.id),
                      )
                          .animate()
                          .fadeIn(
                            duration: 500.ms,
                            delay: (index * 80).ms,
                            curve: Curves.easeOut,
                          )
                          .slideY(
                            begin: 0.05,
                            end: 0,
                            duration: 500.ms,
                            delay: (index * 80).ms,
                          );
                    },
                  ),
                ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 120),
              ),
            ],
          ),
        ),

        // ── Floating execution overlay ──
        if (isExecuting && executingAbility != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 100,
            child: _ExecutionOverlay(
              ability: executingAbility,
              progress: progress,
            )
                .animate()
                .fadeIn(duration: 300.ms)
                .slideY(begin: 0.3, end: 0, duration: 400.ms, curve: Curves.easeOutCubic),
          ),
      ],
    );
  }

  Future<void> _runAbility(
      WidgetRef ref, Ability ability, BuildContext context) async {
    final executor = ref.read(executionEngineProvider);

    // Set execution state
    ref.read(_executingAbilityProvider.notifier).state = ability;
    ref.read(_isExecutingProvider.notifier).state = true;
    ref.read(_executionProgressProvider.notifier).state = null;

    // Stream execution progress
    try {
      await for (final progress
          in executor.executeWithProgress(ability)) {
        ref.read(_executionProgressProvider.notifier).state = progress;
      }
    } catch (e) {
      debugPrint('[AbilitiesScreen] Execution error: $e');
    }

    // Mark run and update state
    ref.read(abilitiesProvider.notifier).markRun(ability.id);

    final finalProgress = ref.read(_executionProgressProvider);
    final succeeded = finalProgress?.stepSucceeded ?? false;

    // Brief delay to let user see the final status
    await Future.delayed(const Duration(seconds: 2));

    // Clear execution state
    ref.read(_isExecutingProvider.notifier).state = false;
    ref.read(_executingAbilityProvider.notifier).state = null;
    ref.read(_executionProgressProvider.notifier).state = null;

    // Show completion snackbar
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            succeeded
                ? '✅ "${ability.name}" completed!'
                : '⚠️ "${ability.name}" had issues',
          ),
          backgroundColor: succeeded
              ? AppColors.success.withOpacity(0.9)
              : AppColors.warning.withOpacity(0.9),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }
}

/// Non-blocking floating overlay showing real-time execution state.
class _ExecutionOverlay extends StatelessWidget {
  final Ability ability;
  final ExecutionProgress? progress;

  const _ExecutionOverlay({
    required this.ability,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final currentStep = progress?.currentStep ?? 0;
    final totalSteps = progress?.totalSteps ?? 1;
    final description = progress?.stepDescription ?? 'Preparing...';
    final stepSucceeded = progress?.stepSucceeded ?? true;
    final progressValue = totalSteps > 0 ? currentStep / totalSteps : 0.0;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated.withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: stepSucceeded
              ? AppColors.accent.withOpacity(0.3)
              : AppColors.warning.withOpacity(0.3),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.accent.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  ability.icon,
                  size: 18,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '▶ Running "${ability.name}"',
                      style: AppTypography.titleSmall.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Step $currentStep of $totalSteps',
                      style: AppTypography.labelSmall.copyWith(
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
              ),
              // Animated spinner
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  value: progressValue > 0 && progressValue < 1
                      ? progressValue
                      : null,
                  strokeWidth: 2.5,
                  color: AppColors.accent,
                  backgroundColor: AppColors.glassFill,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progressValue,
              backgroundColor: AppColors.glassFill,
              color: stepSucceeded ? AppColors.accent : AppColors.warning,
              minHeight: 4,
            ),
          ),
          const SizedBox(height: 10),

          // Step description
          Row(
            children: [
              Icon(
                stepSucceeded
                    ? Icons.check_circle_outline_rounded
                    : Icons.error_outline_rounded,
                size: 14,
                color: stepSucceeded
                    ? AppColors.success
                    : AppColors.warning,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  description,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AbilityListCard extends StatelessWidget {
  final Ability ability;
  final bool isRunning;
  final VoidCallback? onRun;
  final VoidCallback? onDelete;

  const _AbilityListCard({
    required this.ability,
    this.isRunning = false,
    this.onRun,
    this.onDelete,
  });

  String _formatDate(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${date.day}/${date.month}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: isRunning ? 0.7 : 1.0,
      duration: const Duration(milliseconds: 300),
      child: GlassContainer(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top row.
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isRunning
                        ? AppColors.accent.withOpacity(0.25)
                        : AppColors.accentMuted,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: isRunning
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: Padding(
                            padding: EdgeInsets.all(11),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.accent,
                            ),
                          ),
                        )
                      : Icon(
                          ability.icon,
                          size: 22,
                          color: AppColors.accent,
                        ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ability.name, style: AppTypography.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        isRunning
                            ? 'Executing...'
                            : 'Created ${_formatDate(ability.createdAt)}',
                        style: AppTypography.labelSmall.copyWith(
                          color: isRunning
                              ? AppColors.accent
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                ConfidenceRing(
                  confidence: ability.confidence,
                  size: 44,
                  strokeWidth: 2.5,
                  child: Text(
                    '${(ability.confidence * 100).toInt()}',
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              ability.description,
              style: AppTypography.bodyMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpacing.base),
            if (ability.tags.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: ability.tags.map((tag) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.glassFill,
                      borderRadius: AppRadius.borderFull,
                      border: Border.all(
                        color: AppColors.glassBorder,
                        width: 0.5,
                      ),
                    ),
                    child: Text(
                      tag,
                      style: AppTypography.labelSmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.base),
            ],
            // Action buttons.
            Row(
              children: [
                Expanded(
                  child: _RunButton(
                    onPressed: onRun,
                    isRunning: isRunning,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                GlassIconButton(
                  icon: Icons.edit_outlined,
                  onPressed: () {},
                  size: 40,
                  iconSize: 18,
                ),
                const SizedBox(width: AppSpacing.sm),
                GlassIconButton(
                  icon: Icons.delete_outline_rounded,
                  onPressed: onDelete ?? () {},
                  size: 40,
                  iconSize: 18,
                  iconColor: AppColors.error.withOpacity(0.7),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RunButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool isRunning;
  const _RunButton({required this.onPressed, this.isRunning = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        height: 40,
        decoration: BoxDecoration(
          color: isRunning
              ? AppColors.accent.withOpacity(0.06)
              : AppColors.accent.withOpacity(0.12),
          borderRadius: AppRadius.borderSm,
          border: Border.all(
            color: isRunning
                ? AppColors.accent.withOpacity(0.15)
                : AppColors.accent.withOpacity(0.25),
            width: 0.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isRunning ? Icons.hourglass_top_rounded : Icons.play_arrow_rounded,
              color: isRunning
                  ? AppColors.accent.withOpacity(0.5)
                  : AppColors.accent,
              size: 18,
            ),
            const SizedBox(width: 6),
            Text(
              isRunning ? 'Running...' : 'Run',
              style: AppTypography.labelLarge.copyWith(
                color: isRunning
                    ? AppColors.accent.withOpacity(0.5)
                    : AppColors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
