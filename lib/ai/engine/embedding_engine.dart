/// Semantic embedding engine for similarity search.
///
/// Converts abilities, queries, and workflow descriptions
/// into vector embeddings for semantic matching and retrieval.
abstract class EmbeddingEngine {
  /// Initialize the embedding model.
  Future<void> initialize();

  /// Generate an embedding vector for text input.
  Future<List<double>> embed(String text);

  /// Find the most similar items from a corpus.
  Future<List<SimilarityResult>> findSimilar({
    required String query,
    required List<String> corpus,
    int topK = 5,
  });

  /// Release resources.
  Future<void> dispose();
}

/// A similarity search result.
class SimilarityResult {
  final int index;
  final double score;
  final String text;

  const SimilarityResult({
    required this.index,
    required this.score,
    required this.text,
  });
}
