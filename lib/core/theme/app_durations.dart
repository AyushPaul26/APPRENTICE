/// Apprentice AI animation timing tokens.
///
/// Slow, smooth, premium. Nothing should feel snappy or jarring.
/// The app should breathe.
class AppDurations {
  AppDurations._();

  /// Quick micro-interactions (opacity, scale).
  static const Duration fast = Duration(milliseconds: 200);

  /// Standard transitions (page content, cards).
  static const Duration medium = Duration(milliseconds: 350);

  /// Deliberate, premium transitions (panels, modals).
  static const Duration slow = Duration(milliseconds: 500);

  /// Grand entrances (page transitions, hero moments).
  static const Duration glacial = Duration(milliseconds: 800);

  /// Ambient looping animations (background gradients).
  static const Duration ambient = Duration(milliseconds: 8000);

  /// Stagger delay between list items.
  static const Duration stagger = Duration(milliseconds: 80);
}
