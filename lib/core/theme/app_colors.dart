import 'dart:ui';

/// Apprentice AI color system.
///
/// Dark mode first. Every color is intentional.
/// The palette creates depth through layered transparency
/// rather than opaque surfaces.
class AppColors {
  AppColors._();

  // ── Canvas ──────────────────────────────────────────────
  static const Color background = Color(0xFF0A0A0F);
  static const Color surface = Color(0xFF12121A);
  static const Color surfaceElevated = Color(0xFF1A1A25);

  // ── Glass ───────────────────────────────────────────────
  static const Color glassFill = Color(0x0FFFFFFF); // 6% white
  static const Color glassFillHover = Color(0x1AFFFFFF); // 10% white
  static const Color glassBorder = Color(0x1AFFFFFF); // 10% white
  static const Color glassBorderActive = Color(0x33FFFFFF); // 20% white
  static const Color glassGlow = Color(0x0D64C8FF); // 5% cyan glow

  // ── Accent ──────────────────────────────────────────────
  static const Color accent = Color(0xFF00D4FF); // electric cyan
  static const Color accentSoft = Color(0xFF0A84FF); // calmer blue
  static const Color accentMuted = Color(0x3300D4FF); // 20% cyan
  static const Color accentGlow = Color(0x1A00D4FF); // 10% cyan

  // ── Text ────────────────────────────────────────────────
  static const Color textPrimary = Color(0xFFF5F5F7);
  static const Color textSecondary = Color(0x99FFFFFF); // 60% white
  static const Color textTertiary = Color(0x59FFFFFF); // 35% white
  static const Color textDisabled = Color(0x26FFFFFF); // 15% white

  // ── Semantic ────────────────────────────────────────────
  static const Color success = Color(0xFF30D158);
  static const Color successMuted = Color(0x3330D158);
  static const Color warning = Color(0xFFFFD60A);
  static const Color warningMuted = Color(0x33FFD60A);
  static const Color error = Color(0xFFFF453A);
  static const Color errorMuted = Color(0x33FF453A);

  // ── Gradient Stops (for animated background) ────────────
  static const Color gradientDeep = Color(0xFF050510);
  static const Color gradientCyan = Color(0xFF0A1628);
  static const Color gradientPurple = Color(0xFF0F0A1E);
  static const Color gradientMid = Color(0xFF080818);

  // ── Nav Bar ─────────────────────────────────────────────
  static const Color navBarFill = Color(0xE6101018); // 90% opaque dark
  static const Color navBarBorder = Color(0x1AFFFFFF);
  static const Color navBarActive = accent;
  static const Color navBarInactive = Color(0x66FFFFFF); // 40% white
}
