import '../models/teaching_session.dart';

/// Interface to the Gemma 4 on-device language model.
///
/// Handles all direct LLM interactions — intent parsing,
/// natural language understanding, and conversational
/// clarification during teaching sessions.
abstract class GemmaEngine {
  /// Initialize the Gemma model (load weights, warm up).
  Future<void> initialize();

  /// Parse user's spoken/typed intent into structured form.
  Future<String> parseIntent(String rawInput);

  /// Generate a natural language summary of a teaching session.
  Future<String> summarizeSession(TeachingSession session);

  /// Ask the user a clarifying question about a workflow step.
  Future<String> generateClarification({
    required String context,
    required String ambiguity,
  });

  /// Check if the engine is ready for inference.
  bool get isReady;

  /// Release resources.
  Future<void> dispose();
}
