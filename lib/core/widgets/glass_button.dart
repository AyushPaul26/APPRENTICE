import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/app_durations.dart';

/// A premium translucent button with frosted glass effect.
///
/// Supports filled (accent) and outlined (glass) variants.
class GlassButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;
  final bool expanded;
  final double height;

  const GlassButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.filled = false,
    this.expanded = false,
    this.height = 52,
  });

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      reverseDuration: const Duration(milliseconds: 250),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final opacity = enabled ? 1.0 : 0.4;

    Widget button = AnimatedOpacity(
      opacity: opacity,
      duration: AppDurations.fast,
      child: ClipRRect(
        borderRadius: AppRadius.borderMd,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: AnimatedContainer(
            duration: AppDurations.fast,
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            decoration: BoxDecoration(
              color: widget.filled
                  ? AppColors.accent.withOpacity(0.15)
                  : AppColors.glassFill,
              borderRadius: AppRadius.borderMd,
              border: Border.all(
                color: widget.filled
                    ? AppColors.accent.withOpacity(0.3)
                    : AppColors.glassBorder,
                width: 0.5,
              ),
            ),
            child: Row(
              mainAxisSize:
                  widget.expanded ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: 18,
                    color: widget.filled
                        ? AppColors.accent
                        : AppColors.textPrimary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Text(
                  widget.label,
                  style: AppTypography.labelLarge.copyWith(
                    color: widget.filled
                        ? AppColors.accent
                        : AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (enabled) {
      button = GestureDetector(
        onTapDown: (_) => _controller.forward(),
        onTapUp: (_) {
          _controller.reverse();
          widget.onPressed!();
        },
        onTapCancel: () => _controller.reverse(),
        child: ScaleTransition(scale: _scale, child: button),
      );
    }

    return button;
  }
}
