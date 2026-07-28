import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_durations.dart';

/// Slowly morphing animated gradient background.
///
/// Creates the "alive" feeling of the app canvas.
/// Uses two orbiting gradient centers that shift over an 8-second loop.
class AnimatedGradientBackground extends StatefulWidget {
  final Widget child;

  const AnimatedGradientBackground({
    super.key,
    required this.child,
  });

  @override
  State<AnimatedGradientBackground> createState() =>
      _AnimatedGradientBackgroundState();
}

class _AnimatedGradientBackgroundState extends State<AnimatedGradientBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppDurations.ambient,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final angle = t * 2 * math.pi;

        // Two orbiting focal points create subtle movement.
        final center1 = Alignment(
          0.3 * math.cos(angle),
          0.3 * math.sin(angle) - 0.3,
        );
        final center2 = Alignment(
          0.3 * math.cos(angle + math.pi),
          0.3 * math.sin(angle + math.pi) + 0.3,
        );

        return Container(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: center1,
              radius: 1.5,
              colors: const [
                AppColors.gradientCyan,
                AppColors.gradientDeep,
              ],
              stops: const [0.0, 0.7],
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: center2,
                radius: 1.2,
                colors: [
                  AppColors.gradientPurple.withOpacity(0.6),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.6],
              ),
            ),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
