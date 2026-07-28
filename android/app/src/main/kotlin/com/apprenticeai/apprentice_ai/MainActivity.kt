package com.apprenticeai.apprentice_ai

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.provider.Settings
import android.text.TextUtils
import android.util.Log
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.NonNull
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

class MainActivity: FlutterFragmentActivity() {
    private val CHANNEL = "com.apprenticeai/execution"
    private val TAG = "MainActivityCapture"

    /** Pending MethodChannel result for the async MediaProjection permission prompt. */
    private var pendingCaptureResult: MethodChannel.Result? = null

    /** ActivityResult launcher for MediaProjection permission. */
    private lateinit var mediaProjectionLauncher: ActivityResultLauncher<Intent>

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Register the MediaProjection permission launcher (must be in onCreate/configureFlutterEngine)
        mediaProjectionLauncher = registerForActivityResult(
            ActivityResultContracts.StartActivityForResult()
        ) { result ->
            val pending = pendingCaptureResult
            pendingCaptureResult = null

            if (result.resultCode == Activity.RESULT_OK && result.data != null) {
                // User granted permission — start the foreground capture service
                val serviceIntent = Intent(this, ScreenCaptureService::class.java).apply {
                    putExtra("resultCode", result.resultCode)
                    putExtra("data", result.data)
                }

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(serviceIntent)
                } else {
                    startService(serviceIntent)
                }

                Log.d(TAG, "ScreenCaptureService started after permission grant")
                pending?.success(true)
            } else {
                Log.w(TAG, "MediaProjection permission DENIED")
                pending?.success(false)
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                // ─────────────────────────────────────────
                // Existing handlers (unchanged)
                // ─────────────────────────────────────────
                "startRecording" -> {
                    if (ApprenticeAccessibilityService.isServiceRunning()) {
                        ApprenticeAccessibilityService.startRecording()
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "stopRecording" -> {
                    val eventsJson = ApprenticeAccessibilityService.stopRecording()
                    result.success(eventsJson)
                }
                "replayActions" -> {
                    val eventsJson = call.argument<String>("events") ?: "[]"
                    val service = ApprenticeAccessibilityService.instance
                    if (service != null) {
                        service.replayActions(eventsJson) { success ->
                            result.success(success)
                        }
                    } else {
                        // Service not running — try launching app directly as fallback
                        result.success(false)
                    }
                }
                "isServiceEnabled" -> {
                    val isEnabled = isAccessibilityServiceEnabled(this@MainActivity)
                    val isRunning = ApprenticeAccessibilityService.isServiceRunning()
                    result.success(isEnabled && isRunning)
                }
                "openAccessibilitySettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "launchApp" -> {
                    val appName = call.argument<String>("appName")?.lowercase() ?: ""
                    val success = launchTargetApp(appName)
                    result.success(success)
                }

                // ─────────────────────────────────────────
                // NEW: Screen Capture (MediaProjection) handlers
                // ─────────────────────────────────────────

                "startScreenCapture" -> {
                    try {
                        val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                        pendingCaptureResult = result  // Hold result — resolved asynchronously
                        mediaProjectionLauncher.launch(mpm.createScreenCaptureIntent())
                        Log.d(TAG, "MediaProjection permission prompt launched")
                        // result is resolved in the ActivityResult callback above
                    } catch (e: Exception) {
                        Log.e(TAG, "startScreenCapture error: ${e.message}")
                        pendingCaptureResult = null
                        result.success(false)
                    }
                }

                "stopScreenCapture" -> {
                    try {
                        val captureService = ScreenCaptureService.instance
                        val response = JSONObject()

                        if (captureService != null) {
                            captureService.stopCapture()

                            // Collect all saved frame paths
                            val framePaths = JSONArray()
                            for (path in ScreenCaptureService.capturedFramePaths) {
                                framePaths.put(path)
                            }
                            response.put("framePaths", framePaths)
                            response.put("frameCount", ScreenCaptureService.capturedFramePaths.size)

                            // Stop the foreground service
                            val serviceIntent = Intent(this, ScreenCaptureService::class.java)
                            stopService(serviceIntent)
                        } else {
                            response.put("framePaths", JSONArray())
                            response.put("frameCount", 0)
                        }

                        // Collect UI trees from recorded events (if recording was active)
                        val uiTrees = JSONArray()
                        val eventsJson = ApprenticeAccessibilityService.stopRecording()
                        try {
                            val events = JSONArray(eventsJson)
                            for (i in 0 until events.length()) {
                                val ev = events.getJSONObject(i)
                                if (ev.has("uiTree")) {
                                    uiTrees.put(ev.getJSONObject("uiTree"))
                                }
                            }
                        } catch (_: Exception) {}
                        response.put("uiTrees", uiTrees)
                        response.put("events", eventsJson)

                        Log.d(TAG, "stopScreenCapture — ${response.optInt("frameCount")} frames, ${uiTrees.length()} trees")
                        result.success(response.toString())
                    } catch (e: Exception) {
                        Log.e(TAG, "stopScreenCapture error: ${e.message}")
                        result.success("{}")
                    }
                }

                "getCurrentScreenState" -> {
                    try {
                        val response = JSONObject()

                        // Live screenshot
                        val screenshotPath = ScreenCaptureService.instance?.captureCurrentFrame() ?: ""
                        response.put("screenshotPath", screenshotPath)

                        // Live UI tree
                        val a11yService = ApprenticeAccessibilityService.instance
                        if (a11yService != null) {
                            response.put("uiTree", a11yService.dumpActiveWindowTree())
                        } else {
                            response.put("uiTree", JSONObject().put("error", "accessibility_service_not_running"))
                        }

                        result.success(response.toString())
                    } catch (e: Exception) {
                        Log.e(TAG, "getCurrentScreenState error: ${e.message}")
                        result.success("{}")
                    }
                }

                // ─────────────────────────────────────────
                // On-device Gemma LLM inference (MediaPipe)
                // ─────────────────────────────────────────

                "initLocalGemma" -> {
                    val modelPath = call.argument<String>("modelPath")
                    if (modelPath.isNullOrBlank()) {
                        result.error("INVALID_ARG", "modelPath is required", null)
                        return@setMethodCallHandler
                    }
                    lifecycleScope.launch(Dispatchers.Default) {
                        try {
                            GemmaLocalEngine.initialize(applicationContext, modelPath)
                            runOnUiThread { result.success(true) }
                        } catch (e: Exception) {
                            Log.e(TAG, "initLocalGemma failed: ${e.message}", e)
                            runOnUiThread {
                                result.error("INIT_FAILED", e.message ?: "Unknown error", null)
                            }
                        }
                    }
                }

                "runGemmaInference" -> {
                    val prompt = call.argument<String>("prompt")
                    if (prompt.isNullOrBlank()) {
                        result.error("INVALID_ARG", "prompt is required", null)
                        return@setMethodCallHandler
                    }
                    if (!GemmaLocalEngine.isReady) {
                        result.error("NOT_READY", "Gemma model is not loaded. Call initLocalGemma first.", null)
                        return@setMethodCallHandler
                    }
                    lifecycleScope.launch(Dispatchers.Default) {
                        try {
                            val response = GemmaLocalEngine.generateResponse(prompt)
                            runOnUiThread { result.success(response) }
                        } catch (e: Exception) {
                            Log.e(TAG, "runGemmaInference failed: ${e.message}", e)
                            runOnUiThread {
                                result.error("INFERENCE_FAILED", e.message ?: "Unknown error", null)
                            }
                        }
                    }
                }

                // ─────────────────────────────────────────
                // Agentic Skill Spec execution (Sense-Plan-Act)
                // ─────────────────────────────────────────

                "executeSkillSpec" -> {
                    val specJson = call.argument<String>("specJson")
                    if (specJson.isNullOrBlank()) {
                        result.error("INVALID_ARG", "specJson is required", null)
                        return@setMethodCallHandler
                    }
                    val service = ApprenticeAccessibilityService.instance
                    if (service == null) {
                        result.error("SERVICE_NOT_RUNNING", "Accessibility Service is not running", null)
                        return@setMethodCallHandler
                    }
                    // The replaySkillSpec callback is posted to main thread
                    service.replaySkillSpec(specJson) { resultJson ->
                        result.success(resultJson)
                    }
                }

                // ─────────────────────────────────────────
                // Gemma model status
                // ─────────────────────────────────────────

                "isGemmaLoaded" -> {
                    result.success(GemmaLocalEngine.isReady)
                }

                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    private fun launchTargetApp(appName: String): Boolean {
        try {
            val pm = packageManager

            // Try by package name first (most reliable)
            val packageNames = when {
                appName.contains("gallery") || appName.contains("photo") -> listOf(
                    "com.sec.android.gallery3d",          // Samsung Gallery
                    "com.google.android.apps.photos",     // Google Photos
                    "com.miui.gallery",                    // Xiaomi Gallery
                    "com.oneplus.gallery",                 // OnePlus Gallery
                )
                appName.contains("camera") -> listOf(
                    "com.sec.android.app.camera",
                    "com.google.android.GoogleCamera",
                )
                else -> listOf(appName)
            }

            for (pkg in packageNames) {
                val intent = pm.getLaunchIntentForPackage(pkg)
                if (intent != null) {
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    return true
                }
            }
        } catch (e: Exception) {
            // Fallback failed
        }
        return false
    }

    private fun isAccessibilityServiceEnabled(context: Context): Boolean {
        val prefString = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false

        val colonSplitter = TextUtils.SimpleStringSplitter(':')
        colonSplitter.setString(prefString)

        while (colonSplitter.hasNext()) {
            val componentName = colonSplitter.next()
            if (componentName.contains(context.packageName, ignoreCase = true)) {
                return true
            }
        }
        return false
    }
}
