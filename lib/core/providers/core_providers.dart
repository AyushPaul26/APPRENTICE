import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Core shared providers used across the application.
///
/// Feature-specific providers live in their own feature directories.
/// AI engine providers live in lib/ai/providers/.
/// This file contains only truly cross-cutting concerns.

/// Whether the app has completed initialization.
final appInitializedProvider = StateProvider<bool>((ref) => true);
