import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/glass_container.dart';
import '../../../ai/downloader/gemma_downloader.dart';
import '../../abilities/providers/abilities_providers.dart';
import '../../teach/providers/teach_providers.dart';

/// Clean, real SettingsScreen showing:
///  - Accessibility Service status (Active / Disabled)
///  - MediaProjection Permission status
///  - Local Gemma 4 Model Weights (Loaded in GPU RAM / Not Downloaded)
///  - AI model download controls
///  - Storage summary
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  static const _platform = MethodChannel('com.apprenticeai/execution');

  bool _isGemmaLoaded = false;
  bool _isCheckingGemma = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAllStatuses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAllStatuses();
    }
  }

  Future<void> _checkAllStatuses() async {
    final controller = ref.read(teachControllerProvider);
    await controller.checkAccessibilityService();
    await _checkGemmaLoaded();
  }

  Future<void> _checkGemmaLoaded() async {
    setState(() => _isCheckingGemma = true);
    try {
      // Try the native isGemmaLoaded handler
      final result = await _platform.invokeMethod<bool>('isGemmaLoaded');
      setState(() {
        _isGemmaLoaded = result ?? false;
        _isCheckingGemma = false;
      });
    } on MissingPluginException {
      // Handler doesn't exist — try inference with a test prompt
      try {
        await _platform.invokeMethod<String>(
          'runGemmaInference',
          {'prompt': 'test'},
        );
        setState(() {
          _isGemmaLoaded = true;
          _isCheckingGemma = false;
        });
      } catch (_) {
        setState(() {
          _isGemmaLoaded = false;
          _isCheckingGemma = false;
        });
      }
    } catch (_) {
      setState(() {
        _isGemmaLoaded = false;
        _isCheckingGemma = false;
      });
    }
  }

  Future<void> _initGemmaModel() async {
    final downloadState = ref.read(gemmaDownloaderProvider);
    if (downloadState.status != GemmaDownloadStatus.downloaded) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Download the model first before loading'),
            backgroundColor: AppColors.warning.withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
      return;
    }

    setState(() => _isCheckingGemma = true);

    try {
      final downloader = ref.read(gemmaDownloaderProvider.notifier);
      final modelFile = await downloader.getModelFile();

      await _platform.invokeMethod<bool>('initLocalGemma', {
        'modelPath': modelFile.path,
      });

      setState(() {
        _isGemmaLoaded = true;
        _isCheckingGemma = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('✅ Gemma model loaded into GPU RAM'),
            backgroundColor: AppColors.success.withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isGemmaLoaded = false;
        _isCheckingGemma = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load model: ${e.toString().length > 60 ? '${e.toString().substring(0, 60)}...' : e}'),
            backgroundColor: AppColors.error.withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final abilitiesCount = ref.watch(abilitiesCountProvider);
    final downloadState = ref.watch(gemmaDownloaderProvider);
    final isAccessibilityEnabled = ref.watch(accessibilityEnabledProvider);

    return SafeArea(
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
              child: Text('Settings', style: AppTypography.displayMedium)
                  .animate()
                  .fadeIn(duration: 500.ms),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pagePadding,
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // ═══════════════════════════════════════════
                //  SYSTEM STATUS
                // ═══════════════════════════════════════════

                const _SectionTitle(title: 'System Status')
                    .animate()
                    .fadeIn(duration: 500.ms),
                const SizedBox(height: AppSpacing.md),

                // ── Accessibility Service ──
                _StatusTile(
                  icon: Icons.accessibility_new_rounded,
                  title: 'Accessibility Service',
                  subtitle: isAccessibilityEnabled
                      ? 'Active — Ready to record & replay actions'
                      : 'Required for recording & replaying screen actions',
                  status: isAccessibilityEnabled
                      ? _StatusLevel.active
                      : _StatusLevel.disabled,
                  actionWidget: isAccessibilityEnabled
                      ? null
                      : _SmallActionButton(
                          label: 'Enable',
                          onPressed: () async {
                            try {
                              await _platform
                                  .invokeMethod('openAccessibilitySettings');
                            } catch (_) {}
                          },
                        ),
                ),
                const SizedBox(height: AppSpacing.sm),

                // ── MediaProjection Permission ──
                _StatusTile(
                  icon: Icons.screen_share_rounded,
                  title: 'MediaProjection Permission',
                  subtitle: isAccessibilityEnabled
                      ? 'Granted per-session during recording'
                      : 'Requested when you start a recording session',
                  status: isAccessibilityEnabled
                      ? _StatusLevel.active
                      : _StatusLevel.info,
                  actionWidget: null,
                ),
                const SizedBox(height: AppSpacing.sm),

                // ── Gemma Model Status ──
                _StatusTile(
                  icon: Icons.memory_rounded,
                  title: 'Local Gemma 4 Model Weights',
                  subtitle: _isCheckingGemma
                      ? 'Checking status...'
                      : _isGemmaLoaded
                          ? 'Loaded in GPU RAM — Ready for inference'
                          : downloadState.status ==
                                  GemmaDownloadStatus.downloaded
                              ? 'Downloaded but not loaded into GPU RAM'
                              : 'Not downloaded — Download model first',
                  status: _isCheckingGemma
                      ? _StatusLevel.info
                      : _isGemmaLoaded
                          ? _StatusLevel.active
                          : downloadState.status ==
                                  GemmaDownloadStatus.downloaded
                              ? _StatusLevel.warning
                              : _StatusLevel.disabled,
                  actionWidget: _isCheckingGemma
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.accent,
                          ),
                        )
                      : _isGemmaLoaded
                          ? null
                          : downloadState.status ==
                                  GemmaDownloadStatus.downloaded
                              ? _SmallActionButton(
                                  label: 'Load',
                                  onPressed: _initGemmaModel,
                                )
                              : null,
                ),

                const SizedBox(height: AppSpacing.sectionGap),

                // ═══════════════════════════════════════════
                //  AI MODEL DOWNLOAD
                // ═══════════════════════════════════════════

                const _SectionTitle(title: 'Dedicated AI Engine Model')
                    .animate()
                    .fadeIn(duration: 500.ms, delay: 50.ms),
                const SizedBox(height: AppSpacing.md),
                GlassContainer(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.psychology_rounded,
                              color: AppColors.accent,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'google/gemma-4-E2B-it',
                                  style: AppTypography.titleSmall.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Exclusive dedicated vision & action AI model',
                                  style: AppTypography.bodySmall.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (downloadState.status ==
                          GemmaDownloadStatus.downloading) ...[
                        LinearProgressIndicator(
                          value: downloadState.progress,
                          backgroundColor: AppColors.surface,
                          color: AppColors.accent,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Downloading: ${(downloadState.progress * 100).toInt()}%',
                              style: AppTypography.labelSmall,
                            ),
                            Text(
                              downloadState.speedText,
                              style: AppTypography.labelSmall.copyWith(
                                color: AppColors.accent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        OutlinedButton.icon(
                          onPressed: () {
                            ref
                                .read(gemmaDownloaderProvider.notifier)
                                .cancelDownload();
                          },
                          icon: const Icon(Icons.cancel_rounded, size: 16),
                          label: const Text('Cancel Download'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.error,
                          ),
                        ),
                      ] else if (downloadState.status ==
                          GemmaDownloadStatus.downloaded) ...[
                        Row(
                          children: [
                            const Icon(Icons.check_circle_rounded,
                                color: AppColors.success, size: 18),
                            const SizedBox(width: 8),
                            Text(
                              'Model installed on device',
                              style: AppTypography.bodyMedium.copyWith(
                                color: AppColors.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: () {
                                ref
                                    .read(gemmaDownloaderProvider.notifier)
                                    .deleteModel();
                                setState(() => _isGemmaLoaded = false);
                              },
                              icon:
                                  const Icon(Icons.delete_outline, size: 16),
                              label: const Text('Delete'),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ] else if (downloadState.status ==
                          GemmaDownloadStatus.failed) ...[
                        Row(
                          children: [
                            const Icon(Icons.error_outline_rounded,
                                color: AppColors.error, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                downloadState.errorMessage ?? 'Download failed',
                                style: AppTypography.bodySmall.copyWith(
                                  color: AppColors.error,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ElevatedButton.icon(
                          onPressed: () {
                            ref
                                .read(gemmaDownloaderProvider.notifier)
                                .startDownload();
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Retry Download'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: Colors.black,
                            minimumSize: const Size.fromHeight(42),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ] else ...[
                        ElevatedButton.icon(
                          onPressed: () {
                            ref
                                .read(gemmaDownloaderProvider.notifier)
                                .startDownload();
                          },
                          icon:
                              const Icon(Icons.download_rounded, size: 18),
                          label: const Text(
                              'Download google/gemma-4-E2B-it'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: Colors.black,
                            minimumSize: const Size.fromHeight(42),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.sectionGap),

                // ═══════════════════════════════════════════
                //  STORAGE & ABILITIES
                // ═══════════════════════════════════════════

                const _SectionTitle(title: 'Storage & Abilities')
                    .animate()
                    .fadeIn(duration: 500.ms, delay: 100.ms),
                const SizedBox(height: AppSpacing.md),
                _SettingsTile(
                  icon: Icons.storage_rounded,
                  title: 'Learned Abilities',
                  subtitle:
                      '$abilitiesCount ability profile${abilitiesCount == 1 ? '' : 's'} saved on-device',
                  trailing: Text(
                    '$abilitiesCount',
                    style: AppTypography.titleSmall.copyWith(
                      color: AppColors.accent,
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.sectionGap),

                // ═══════════════════════════════════════════
                //  ABOUT
                // ═══════════════════════════════════════════

                const _SectionTitle(title: 'About')
                    .animate()
                    .fadeIn(duration: 500.ms, delay: 150.ms),
                const SizedBox(height: AppSpacing.md),
                const _SettingsTile(
                  icon: Icons.info_outline_rounded,
                  title: 'Apprentice AI',
                  subtitle:
                      'Version 1.0.0 • Powered by google/gemma-4-E2B-it',
                  trailing: Icon(
                    Icons.check_circle_outline_rounded,
                    color: AppColors.accent,
                    size: 20,
                  ),
                ),

                const SizedBox(height: 120),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  SUPPORTING WIDGETS
// ═══════════════════════════════════════════════════════════

enum _StatusLevel { active, warning, disabled, info }

class _StatusTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final _StatusLevel status;
  final Widget? actionWidget;

  const _StatusTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.status,
    this.actionWidget,
  });

  Color get _statusColor {
    switch (status) {
      case _StatusLevel.active:
        return AppColors.success;
      case _StatusLevel.warning:
        return AppColors.warning;
      case _StatusLevel.disabled:
        return AppColors.error;
      case _StatusLevel.info:
        return AppColors.textTertiary;
    }
  }

  String get _statusLabel {
    switch (status) {
      case _StatusLevel.active:
        return 'Active';
      case _StatusLevel.warning:
        return 'Ready';
      case _StatusLevel.disabled:
        return 'Disabled';
      case _StatusLevel.info:
        return 'Info';
    }
  }

  IconData get _statusIcon {
    switch (status) {
      case _StatusLevel.active:
        return Icons.check_circle_rounded;
      case _StatusLevel.warning:
        return Icons.warning_amber_rounded;
      case _StatusLevel.disabled:
        return Icons.cancel_rounded;
      case _StatusLevel.info:
        return Icons.info_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _statusColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: _statusColor),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: AppTypography.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(_statusIcon, size: 14, color: _statusColor),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        _statusLabel,
                        style: AppTypography.labelSmall.copyWith(
                          color: _statusColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 10,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (actionWidget != null) actionWidget!,
        ],
      ),
    );
  }
}

class _SmallActionButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _SmallActionButton({
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 8,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: AppTypography.labelSmall.copyWith(
        color: AppColors.textTertiary,
        letterSpacing: 1.5,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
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
              color: AppColors.glassFillHover,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: AppColors.textSecondary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.titleSmall),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}
