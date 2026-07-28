import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Settings providers — control app-wide preferences.

/// Dark mode toggle. Always-on for this design.
final darkModeProvider = StateProvider<bool>((ref) => true);

/// Whether AI processing runs locally on-device.
final localProcessingProvider = StateProvider<bool>((ref) => true);

/// Haptic feedback toggle.
final hapticFeedbackProvider = StateProvider<bool>((ref) => true);

/// Auto-learn from usage patterns.
final autoLearnProvider = StateProvider<bool>((ref) => false);

/// Gemma model download progress (0.0 to 1.0).
/// null = not downloading.
final modelDownloadProgressProvider = StateProvider<double?>((ref) => null);

/// Whether the Gemma model is available locally.
final modelAvailableProvider = StateProvider<bool>((ref) => false);
