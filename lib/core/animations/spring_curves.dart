import 'package:flutter/physics.dart';
import 'package:flutter/animation.dart';

/// Custom spring curves for premium motion.
///
/// These replace the default Material curves with
/// physics-based springs that feel natural and alive.
class SpringCurves {
  SpringCurves._();

  /// Gentle spring for most UI transitions.
  static final Curve gentle = _SpringCurve(
    const SpringDescription(mass: 1, stiffness: 200, damping: 22),
  );

  /// Bouncy spring for delightful micro-interactions.
  static final Curve bouncy = _SpringCurve(
    const SpringDescription(mass: 1, stiffness: 300, damping: 16),
  );

  /// Stiff spring for snappy responses.
  static final Curve stiff = _SpringCurve(
    const SpringDescription(mass: 1, stiffness: 400, damping: 28),
  );

  /// Slow, luxurious spring for ambient animations.
  static final Curve slow = _SpringCurve(
    const SpringDescription(mass: 1.2, stiffness: 100, damping: 18),
  );
}

/// A [Curve] backed by a physics [SpringSimulation].
class _SpringCurve extends Curve {
  final SpringDescription _spring;
  late final SpringSimulation _simulation;

  _SpringCurve(this._spring) {
    _simulation = SpringSimulation(_spring, 0.0, 1.0, 0.0);
  }

  @override
  double transformInternal(double t) {
    return _simulation.x(t).clamp(0.0, 1.0);
  }
}
