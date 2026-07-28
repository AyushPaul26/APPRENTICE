package com.apprenticeai.apprentice_ai

import android.content.Context
import android.util.Log
import com.google.mediapipe.tasks.genai.llminference.LlmInference
import com.google.mediapipe.tasks.genai.llminference.LlmInferenceSession
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/**
 * Thread-safe singleton wrapper for MediaPipe [LlmInference] providing
 * true on-device Gemma LLM inference.
 *
 * Lifecycle:
 *  1. Call [initialize] once with the absolute model file path.
 *  2. Call [generateResponse] for each prompt.
 *  3. Call [close] when inference is no longer needed.
 */
object GemmaLocalEngine {

    private const val TAG = "GemmaLocalEngine"
    private const val MAX_TOKENS = 1024
    private const val TOP_K = 40
    private const val TEMPERATURE = 0.2f

    /** Guards all session / inference operations so only one runs at a time. */
    private val mutex = Mutex()

    private var llmInference: LlmInference? = null
    private var session: LlmInferenceSession? = null

    /** `true` after a successful [initialize] call. */
    @Volatile
    var isReady: Boolean = false
        private set

    // ─────────────────────────────────────────────────────────
    //  Initialization
    // ─────────────────────────────────────────────────────────

    /**
     * Load the Gemma model weights from [modelPath] and prepare the
     * inference session.
     *
     * Must be called from a coroutine (runs on [Dispatchers.Default]).
     *
     * @param context Android context (used by MediaPipe internals).
     * @param modelPath Absolute path to the `.litertlm` model file on device.
     * @throws Exception if model loading fails.
     */
    suspend fun initialize(context: Context, modelPath: String) = mutex.withLock {
        if (isReady && llmInference != null) {
            Log.d(TAG, "Already initialized — skipping")
            return@withLock
        }

        withContext(Dispatchers.Default) {
            Log.d(TAG, "Initializing with model: $modelPath")

            // 1. Build task-level options (model + backend)
            val inferenceOptions = LlmInference.LlmInferenceOptions.builder()
                .setModelPath(modelPath)
                .setMaxTokens(MAX_TOKENS)
                .setPreferredBackend(LlmInference.Backend.GPU)
                .build()

            llmInference = try {
                LlmInference.createFromOptions(context, inferenceOptions).also {
                    Log.d(TAG, "LlmInference created (GPU preferred)")
                }
            } catch (gpuError: Exception) {
                // GPU delegate unavailable — fall back to CPU
                Log.w(TAG, "GPU backend failed, falling back to CPU: ${gpuError.message}")
                val cpuOptions = LlmInference.LlmInferenceOptions.builder()
                    .setModelPath(modelPath)
                    .setMaxTokens(MAX_TOKENS)
                    .setPreferredBackend(LlmInference.Backend.CPU)
                    .build()
                LlmInference.createFromOptions(context, cpuOptions)
            }

            // 2. Build session-level options (sampling parameters)
            createSession()

            isReady = true
            Log.d(TAG, "Initialization complete — ready for inference")
        }
    }

    // ─────────────────────────────────────────────────────────
    //  Inference
    // ─────────────────────────────────────────────────────────

    /**
     * Run a single prompt through the on-device Gemma model.
     *
     * Thread-safe: multiple callers will be serialised via [mutex].
     *
     * @param prompt The full prompt string to send to Gemma.
     * @return The model's generated text response.
     * @throws IllegalStateException if [initialize] has not been called.
     * @throws Exception on inference failure.
     */
    suspend fun generateResponse(prompt: String): String = mutex.withLock {
        check(isReady && llmInference != null) {
            "GemmaLocalEngine has not been initialized. Call initialize() first."
        }

        val safePrompt = if (prompt.length > 3000) {
            Log.w(TAG, "Prompt exceeds 3000 chars (${prompt.length} chars) — truncating for GPU memory safety")
            prompt.substring(0, 3000)
        } else {
            prompt
        }

        return@withLock withContext(Dispatchers.Default) {
            try {
                // Re-create session for each request to avoid stale context
                ensureSession()

                session!!.addQueryChunk(safePrompt)
                val result = session!!.generateResponse()

                Log.d(TAG, "Inference complete — ${result.length} chars generated")
                result
            } catch (t: Throwable) {
                Log.e(TAG, "Native inference error: ${t.message}", t)
                // Attempt session recovery for next call
                closeSession()
                throw Exception("Native inference error: ${t.message}")
            }
        }
    }

    // ─────────────────────────────────────────────────────────
    //  Lifecycle
    // ─────────────────────────────────────────────────────────

    /** Release all native resources. Safe to call multiple times. */
    suspend fun close() = mutex.withLock {
        closeSession()
        try {
            llmInference?.close()
        } catch (e: Exception) {
            Log.w(TAG, "Error closing LlmInference: ${e.message}")
        }
        llmInference = null
        isReady = false
        Log.d(TAG, "Engine closed")
    }

    // ─────────────────────────────────────────────────────────
    //  Private helpers
    // ─────────────────────────────────────────────────────────

    /** Create a fresh inference session with configured sampling parameters. */
    private fun createSession() {
        val sessionOptions = LlmInferenceSession.LlmInferenceSessionOptions.builder()
            .setTopK(TOP_K)
            .setTemperature(TEMPERATURE)
            .build()

        session = LlmInferenceSession.createFromOptions(llmInference!!, sessionOptions)
        Log.d(TAG, "Session created (topK=$TOP_K, temperature=$TEMPERATURE)")
    }

    /** Ensure a valid session exists; create one if needed. */
    private fun ensureSession() {
        if (session == null) {
            createSession()
        }
    }

    /** Close and null the current session, swallowing exceptions. */
    private fun closeSession() {
        try {
            session?.close()
        } catch (e: Exception) {
            Log.w(TAG, "Error closing session: ${e.message}")
        }
        session = null
    }
}
