import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../providers/teach_providers.dart';
import 'widgets/record_button.dart';
import 'widgets/teaching_timeline.dart';

/// The teach screen — "Learning Mode."
///
/// Wired to [TeachController] for real recording sessions
/// that capture real screen actions via AccessibilityService.
class TeachScreen extends ConsumerStatefulWidget {
  const TeachScreen({super.key});

  @override
  ConsumerState<TeachScreen> createState() => _TeachScreenState();
}

class _TeachScreenState extends ConsumerState<TeachScreen> {
  Future<void> _toggleRecording() async {
    final controller = ref.read(teachControllerProvider);
    final isRecording = ref.read(isRecordingProvider);

    if (isRecording) {
      await controller.stopRecording();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('✨ New ability analyzed & saved by google/gemma-4-E2B-it!'),
            backgroundColor: AppColors.success.withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          ),
        );
        // Navigate to Skills/Abilities tab to see the saved skill
        context.go('/abilities');
      }
    } else {
      // 1. Check if Accessibility Service is enabled
      final isServiceEnabled = await controller.checkAccessibilityService();

      if (!isServiceEnabled) {
        if (mounted) {
          _showAccessibilityDialog(controller);
        }
        return;
      }

      // 2. Prompt user for ability name
      final name = await _showNameDialog();
      if (name != null && name.trim().isNotEmpty) {
        ref.read(abilityNameProvider.notifier).state = name.trim();
      }

      // 3. Start real recording
      final started = await controller.startRecording();
      if (!started && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('⚠️ Could not start recording. Ensure Accessibility Service is enabled.'),
            backgroundColor: AppColors.warning.withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 100),
          ),
        );
      }
    }
  }

  void _showAccessibilityDialog(TeachController controller) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Row(
          children: [
            const Icon(Icons.accessibility_new_rounded, color: AppColors.accent, size: 24),
            const SizedBox(width: 10),
            Text('Enable Service', style: AppTypography.titleMedium),
          ],
        ),
        content: Text(
          'Apprentice AI requires Accessibility Service permission to capture your screen taps and replay workflows automatically.\n\nPlease enable Apprentice AI in Android Settings.',
          style: AppTypography.bodyMedium.copyWith(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: AppColors.textTertiary)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              controller.openAccessibilitySettings();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  Future<String?> _showNameDialog() async {
    final textController = TextEditingController(text: 'Delete Recent Photo');
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Text(
          'What are you teaching?',
          style: AppTypography.titleMedium,
        ),
        content: TextField(
          controller: textController,
          autofocus: true,
          style: AppTypography.bodyLarge.copyWith(color: AppColors.textPrimary),
          decoration: InputDecoration(
            hintText: 'e.g. Delete Recent Photo, Order coffee...',
            hintStyle: AppTypography.bodyMedium.copyWith(
              color: AppColors.textTertiary,
            ),
            filled: true,
            fillColor: AppColors.glassFill,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.glassBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.glassBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.accent),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Skip', style: TextStyle(color: AppColors.textTertiary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, textController.text),
            child: const Text('Start', style: TextStyle(color: AppColors.accent)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isRecording = ref.watch(isRecordingProvider);
    final isProcessing = ref.watch(isProcessingProvider);
    final capturedSteps = ref.watch(capturedStepsProvider);
    final duration = ref.watch(sessionDurationProvider);
    final processingStatus = ref.watch(processingStatusProvider);

    // Convert captured WorkflowSteps to TimelineSteps for the UI.
    final timelineSteps = capturedSteps
        .map((s) => TimelineStep(
              title: 'Step ${s.order}: ${s.type.name}',
              description: s.description,
              isCompleted: true,
            ))
        .toList();

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.xl),
          // Header.
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pagePadding,
            ),
            child: Column(
              children: [
                Text(
                  isProcessing
                      ? 'Processing...'
                      : isRecording
                          ? 'Teaching...'
                          : 'Teach Mode',
                  style: AppTypography.displayMedium,
                )
                    .animate()
                    .fadeIn(duration: 500.ms, curve: Curves.easeOut),
                const SizedBox(height: AppSpacing.sm),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    isProcessing
                        ? (processingStatus.isNotEmpty
                            ? processingStatus
                            : 'google/gemma-4-E2B-it is analyzing real events...')
                        : isRecording
                            ? 'Perform your workflow across apps — taps are being recorded!'
                            : 'Tap record to capture real screen actions across apps',
                    key: ValueKey('$isRecording-$isProcessing'),
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                if (isRecording) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '${duration.inMinutes.toString().padLeft(2, '0')}:'
                    '${(duration.inSeconds % 60).toString().padLeft(2, '0')}',
                    style: AppTypography.displayLarge.copyWith(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w300,
                      fontSize: 20,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.huge),
          // Record button.
          if (isProcessing)
            const SizedBox(
              width: 120,
              height: 120,
              child: CircularProgressIndicator(
                color: AppColors.accent,
                strokeWidth: 3,
              ),
            )
          else
            RecordButton(
              isRecording: isRecording,
              onTap: _toggleRecording,
            )
                .animate()
                .fadeIn(duration: 600.ms, delay: 200.ms, curve: Curves.easeOut)
                .scale(begin: const Offset(0.9, 0.9), duration: 600.ms),
          const SizedBox(height: AppSpacing.base),
          // Status label.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              isProcessing
                  ? (processingStatus.isNotEmpty
                      ? processingStatus
                      : 'Analyzing & saving ability...')
                  : isRecording
                      ? 'Recording Taps • Switch apps & perform workflow • Tap to Stop'
                      : 'Tap button to start recording real actions',
              key: ValueKey('label-$isRecording-$isProcessing'),
              style: AppTypography.labelMedium.copyWith(
                color: isRecording
                    ? AppColors.error
                    : AppColors.textTertiary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sectionGap),
          // Capability chips.
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pagePadding,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                const _CapabilityChip(
                  icon: Icons.touch_app_rounded,
                  label: 'Touch Events',
                  enabled: true,
                ),
                _CapabilityChip(
                  icon: Icons.accessibility_new_rounded,
                  label: 'Accessibility',
                  enabled: isRecording,
                ),
                _CapabilityChip(
                  icon: Icons.psychology_outlined,
                  label: 'Gemma',
                  enabled: isRecording || isProcessing,
                ),
              ],
            ),
          )
              .animate()
              .fadeIn(duration: 600.ms, delay: 400.ms),
          const SizedBox(height: AppSpacing.sectionGap),
          // Timeline.
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: TeachingTimeline(steps: timelineSteps),
            ),
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }
}

class _CapabilityChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool enabled;

  const _CapabilityChip({
    required this.icon,
    required this.label,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: enabled ? 1.0 : 0.35,
      duration: const Duration(milliseconds: 300),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: enabled
                  ? AppColors.accent.withOpacity(0.12)
                  : AppColors.glassFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: enabled
                    ? AppColors.accent.withOpacity(0.25)
                    : AppColors.glassBorder,
                width: 0.5,
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: enabled ? AppColors.accent : AppColors.textTertiary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: AppTypography.labelSmall.copyWith(
              color: enabled ? AppColors.accent : AppColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}
