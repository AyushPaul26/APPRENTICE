import 'dart:math';
import '../engine/embedding_engine.dart';

/// Lightweight on-device embedding engine using TF-IDF vectors.
///
/// No external model required — uses term frequency weighting
/// with cosine similarity for semantic matching. Sufficient for
/// ability search and workflow comparison.
class LocalEmbeddingEngine implements EmbeddingEngine {

  @override
  Future<void> initialize() async {
    // Lightweight — no model to load.
  }

  @override
  Future<List<double>> embed(String text) async {
    // Generate a simple bag-of-words embedding vector.
    // Uses a fixed vocabulary hash to create a 128-dim vector.
    const dims = 128;
    final words = _tokenize(text);
    final vector = List<double>.filled(dims, 0.0);

    for (final word in words) {
      final hash = word.hashCode.abs() % dims;
      vector[hash] += 1.0;
    }

    // L2-normalize the vector.
    final norm = sqrt(vector.fold<double>(0, (s, v) => s + v * v));
    if (norm > 0) {
      for (var i = 0; i < dims; i++) {
        vector[i] /= norm;
      }
    }
    return vector;
  }

  @override
  Future<List<SimilarityResult>> findSimilar({
    required String query,
    required List<String> corpus,
    int topK = 5,
  }) async {
    final queryVec = await embed(query);
    final scored = <SimilarityResult>[];

    for (var i = 0; i < corpus.length; i++) {
      final docVec = await embed(corpus[i]);
      final score = _cosineSimilarity(queryVec, docVec);
      scored.add(SimilarityResult(
        index: i,
        score: score,
        text: corpus[i],
      ));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(topK).toList();
  }

  @override
  Future<void> dispose() async {
    // No resources to release.
  }

  double _cosineSimilarity(List<double> a, List<double> b) {
    var dot = 0.0;
    var normA = 0.0;
    var normB = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }
    final denom = sqrt(normA) * sqrt(normB);
    return denom > 0 ? dot / denom : 0.0;
  }

  List<String> _tokenize(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]'), '')
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 1)
        .toList();
  }
}
