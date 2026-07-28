import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../engine/gemma_engine.dart';
import '../engine/ability_engine.dart';
import '../engine/workflow_parser.dart';
import '../engine/skill_memory.dart';
import '../engine/execution_engine.dart';
import '../engine/embedding_engine.dart';
import '../impl/hybrid_gemma_engine.dart';
import '../impl/local_ability_engine.dart';
import '../impl/local_workflow_parser.dart';
import '../impl/local_skill_memory.dart';
import '../impl/local_execution_engine.dart';
import '../impl/local_embedding_engine.dart';

/// Central AI service providers.
///
/// All engines are instantiated once and shared across the app
/// via Riverpod. Feature providers depend on these.

// ── Engine Singletons ──────────────────────────────────

final embeddingEngineProvider = Provider<EmbeddingEngine>((ref) {
  final engine = LocalEmbeddingEngine();
  ref.onDispose(() => engine.dispose());
  return engine;
});

final gemmaEngineProvider = Provider<GemmaEngine>((ref) {
  final engine = HybridGemmaEngine();
  ref.onDispose(() => engine.dispose());
  return engine;
});

final skillMemoryProvider = Provider<SkillMemory>((ref) {
  return LocalSkillMemory();
});

final workflowParserProvider = Provider<WorkflowParser>((ref) {
  return LocalWorkflowParser();
});

final executionEngineProvider = Provider<ExecutionEngine>((ref) {
  return LocalExecutionEngine();
});

final abilityEngineProvider = Provider<AbilityEngine>((ref) {
  final embeddings = ref.read(embeddingEngineProvider);
  return LocalAbilityEngine(embeddingEngine: embeddings);
});

// ── Initialization ─────────────────────────────────────

/// Initializes all AI engines on app startup.
final aiInitProvider = FutureProvider<bool>((ref) async {
  final gemma = ref.read(gemmaEngineProvider);
  final embeddings = ref.read(embeddingEngineProvider);

  await Future.wait([
    gemma.initialize(),
    embeddings.initialize(),
  ]);

  return true;
});
