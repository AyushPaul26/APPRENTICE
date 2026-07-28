import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Apprentice AI shadow and glow tokens.
///
/// Shadows in a dark UI work differently than light UIs.
/// We use glows (colored shadows) and very subtle depth
/// instead of traditional elevation.
class AppShadows {
  AppShadows._();

  /// Subtle depth for glass containers.
  static List<BoxShadow> get glass => [
        BoxShadow(
          color: Colors.black.withOpacity(0.3),
          blurRadius: 24,
          offset: const Offset(0, 8),
          spreadRadius: -4,
        ),
      ];

  /// Cyan accent glow for interactive elements.
  static List<BoxShadow> get accentGlow => [
        BoxShadow(
          color: AppColors.accent.withOpacity(0.15),
          blurRadius: 24,
          spreadRadius: -2,
        ),
        BoxShadow(
          color: AppColors.accent.withOpacity(0.08),
          blurRadius: 48,
          spreadRadius: 0,
        ),
      ];

  /// Soft glow for elevated glass containers.
  static List<BoxShadow> get elevated => [
        BoxShadow(
          color: Colors.black.withOpacity(0.4),
          blurRadius: 32,
          offset: const Offset(0, 12),
          spreadRadius: -6,
        ),
        const BoxShadow(
          color: AppColors.glassGlow,
          blurRadius: 40,
          spreadRadius: -2,
        ),
      ];

  /// No shadow.
  static List<BoxShadow> get none => [];
}
