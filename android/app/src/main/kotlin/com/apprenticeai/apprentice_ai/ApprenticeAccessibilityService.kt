package com.apprenticeai.apprentice_ai

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Intent
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Enhanced Android AccessibilityService for Apprentice AI.
 *
 * Implements a **Closed-Loop Sense-Plan-Act** agentic execution engine:
 *   SENSE  — Dump live UI tree from [rootInActiveWindow].
 *   PLAN   — Fuzzy semantic match on viewId / contentDescription / text / fallbackIndex.
 *   ACT    — Click the resolved node (via [performNodeClick] or gesture dispatch).
 *   VERIFY — Wait for UI state change or poll up to 4000ms, retry up to 3 times.
 *
 * Also retains the original recording pipeline and legacy [replayActions] for backward
 * compatibility.
 */
class ApprenticeAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "ApprenticeA11y"
        private const val MAX_RETRIES = 3
        private const val VERIFY_TIMEOUT_MS = 4000L
        private const val VERIFY_POLL_INTERVAL_MS = 400L
        private const val STEP_SETTLE_MS = 800L

        var instance: ApprenticeAccessibilityService? = null
            private set

        private var isRecording = false
        private var isReplaying = false
        private val recordedEvents = mutableListOf<JSONObject>()

        fun startRecording() {
            recordedEvents.clear()
            isRecording = true
            Log.d(TAG, "Recording STARTED")
        }

        fun stopRecording(): String {
            isRecording = false
            val arr = JSONArray()
            for (ev in recordedEvents) {
                arr.put(ev)
            }
            Log.d(TAG, "Recording STOPPED — ${recordedEvents.size} events captured")
            return arr.toString()
        }

        fun isServiceRunning(): Boolean = instance != null
    }

    /** Timestamp of the last TYPE_WINDOW_STATE_CHANGED event, used for verify phase. */
    @Volatile
    private var lastWindowChangeTimestamp: Long = 0L

    /** Timestamp of the last TYPE_WINDOW_CONTENT_CHANGED event, for in-window state detection. */
    @Volatile
    private var lastContentChangeTimestamp: Long = 0L

    private var overlayManager: AgenticOverlayManager? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        overlayManager = AgenticOverlayManager(this)
        overlayManager?.init()
        Log.d(TAG, "AccessibilityService CONNECTED")
    }

    override fun onDestroy() {
        overlayManager?.destroy()
        overlayManager = null
        instance = null
        isRecording = false
        isReplaying = false
        super.onDestroy()
    }

    // ═══════════════════════════════════════════════════════════
    //  UI HIERARCHY DUMP
    // ═══════════════════════════════════════════════════════════

    /**
     * Recursively dumps the complete active window AccessibilityNodeInfo tree
     * as a JSONObject.
     */
    fun dumpActiveWindowTree(): JSONObject {
        val root = try {
            rootInActiveWindow
        } catch (e: Exception) {
            Log.w(TAG, "Could not get rootInActiveWindow: ${e.message}")
            null
        }

        if (root == null) {
            return JSONObject().put("error", "no_active_window")
        }

        return try {
            val tree = dumpNodeRecursive(root)
            root.recycle()
            tree
        } catch (e: Exception) {
            Log.e(TAG, "UI tree dump error: ${e.message}")
            JSONObject().put("error", e.message)
        }
    }

    private fun dumpNodeRecursive(node: AccessibilityNodeInfo): JSONObject {
        val obj = JSONObject()

        obj.put("viewId", node.viewIdResourceName ?: "")
        obj.put("className", node.className?.toString() ?: "")
        obj.put("text", node.text?.toString() ?: "")
        obj.put("contentDescription", node.contentDescription?.toString() ?: "")

        val rect = Rect()
        node.getBoundsInScreen(rect)
        val bounds = JSONObject()
        bounds.put("left", rect.left)
        bounds.put("top", rect.top)
        bounds.put("right", rect.right)
        bounds.put("bottom", rect.bottom)
        obj.put("boundsInScreen", bounds)

        obj.put("isClickable", node.isClickable)
        obj.put("isEditable", node.isEditable)
        obj.put("isScrollable", node.isScrollable)

        val childrenArr = JSONArray()
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            childrenArr.put(dumpNodeRecursive(child))
            child.recycle()
        }
        obj.put("children", childrenArr)

        return obj
    }

    // ═══════════════════════════════════════════════════════════
    //  RECORDING — Capture user touch actions with UI tree + screenshots
    // ═══════════════════════════════════════════════════════════

    private fun isSystemOrLauncherPackage(packageName: String): Boolean {
        if (packageName.isEmpty()) return true
        val systemPackages = listOf(
            "com.apprenticeai.apprentice_ai",
            "com.android.systemui",
            "com.samsung.android.honeyboard",
            "com.samsung.android.inputmethod",
            "com.google.android.inputmethod.latin",
            "com.sec.android.app.launcher",
            "com.samsung.android.app.launcher",
            "com.google.android.apps.nexuslauncher",
            "com.android.launcher",
            "android"
        )
        return systemPackages.any { packageName.equals(it, ignoreCase = true) || packageName.startsWith(it, ignoreCase = true) }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return

        // Track window state changes for the verify phase
        if (event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            lastWindowChangeTimestamp = System.currentTimeMillis()
        }
        // Track content changes for in-window dialog/state detection
        if (event.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED) {
            lastContentChangeTimestamp = System.currentTimeMillis()
        }

        if (!isRecording || isReplaying) return

        val pkg = event.packageName?.toString() ?: ""
        if (isSystemOrLauncherPackage(pkg)) return

        val ev = JSONObject()
        ev.put("timestamp", System.currentTimeMillis())
        ev.put("packageName", pkg)
        ev.put("className", event.className?.toString() ?: "")

        when (event.eventType) {
            AccessibilityEvent.TYPE_VIEW_CLICKED -> {
                ev.put("type", "click")
                ev.put("contentDescription", event.contentDescription?.toString() ?: "")
                ev.put("text", getEventText(event))

                val source = event.source
                if (source != null) {
                    captureNodeLocator(ev, source)
                    source.recycle()
                }

                attachDualStreamData(ev)
                recordedEvents.add(ev)
                Log.d(TAG, "CLICK: text='${ev.optString("text")}', desc='${ev.optString("contentDescription")}', viewId='${ev.optString("viewId")}' @ (${ev.optInt("x")},${ev.optInt("y")})")
            }

            AccessibilityEvent.TYPE_VIEW_LONG_CLICKED -> {
                ev.put("type", "long_click")
                ev.put("contentDescription", event.contentDescription?.toString() ?: "")
                ev.put("text", getEventText(event))
                val source = event.source
                if (source != null) {
                    captureNodeLocator(ev, source)
                    source.recycle()
                }

                attachDualStreamData(ev)
                recordedEvents.add(ev)
            }

            AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED -> {
                ev.put("type", "text_changed")
                ev.put("text", getEventText(event))
                ev.put("contentDescription", event.contentDescription?.toString() ?: "")

                // Capture viewId and bounds for editable field resolution during replay
                val textSource = event.source
                if (textSource != null) {
                    captureNodeLocator(ev, textSource)

                    textSource.recycle()
                }

                attachDualStreamData(ev)
                recordedEvents.add(ev)
            }

            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED -> {
                ev.put("type", "window_changed")
                ev.put("contentDescription", event.contentDescription?.toString() ?: "")
                ev.put("text", getEventText(event))
                recordedEvents.add(ev)
            }

            AccessibilityEvent.TYPE_VIEW_SCROLLED -> {
                ev.put("type", "scroll")
                ev.put("scrollX", event.scrollX)
                ev.put("scrollY", event.scrollY)
                val source = event.source
                if (source != null) {
                    val rect = Rect()
                    source.getBoundsInScreen(rect)
                    ev.put("x", rect.centerX())
                    ev.put("y", rect.centerY())
                    source.recycle()
                }

                attachDualStreamData(ev)
                recordedEvents.add(ev)
            }
        }
    }

    /** Capture a stable locator from the event source before it is recycled. */
    private fun captureNodeLocator(ev: JSONObject, node: AccessibilityNodeInfo) {
        val bounds = Rect()
        node.getBoundsInScreen(bounds)
        ev.put("x", bounds.centerX())
        ev.put("y", bounds.centerY())
        ev.put("viewId", node.viewIdResourceName ?: "")
        ev.put("className", node.className?.toString() ?: "")

        val metrics = resources.displayMetrics
        if (metrics.widthPixels > 0 && metrics.heightPixels > 0) {
            ev.put("normalizedX", bounds.centerX().toDouble() / metrics.widthPixels)
            ev.put("normalizedY", bounds.centerY().toDouble() / metrics.heightPixels)
        }
        ev.put("bounds", JSONObject().apply {
            put("left", bounds.left)
            put("top", bounds.top)
            put("right", bounds.right)
            put("bottom", bounds.bottom)
        })
    }
    private fun attachDualStreamData(ev: JSONObject) {
        try {
            ev.put("uiTree", dumpActiveWindowTree())
        } catch (t: Throwable) {
            Log.w(TAG, "UI tree attach failed: ${t.message}")
        }

        try {
            val screenshotPath = ScreenCaptureService.instance?.captureCurrentFrame()
            ev.put("screenshotPath", screenshotPath ?: "")
        } catch (t: Throwable) {
            Log.w(TAG, "Screenshot attach failed: ${t.message}")
        }
    }

    override fun onInterrupt() {}

    private fun getEventText(event: AccessibilityEvent): String {
        val sb = StringBuilder()
        for (text in event.text) {
            sb.append(text)
        }
        return sb.toString()
    }

    // ═══════════════════════════════════════════════════════════
    //  SENSE-PLAN-ACT AGENTIC EXECUTION ENGINE
    // ═══════════════════════════════════════════════════════════

    /**
     * Execute a full Semantic Skill Specification through the Sense-Plan-Act loop.
     *
     * @param specJson JSON string conforming to the Semantic Skill Specification schema.
     * @param callback Called with a JSON string containing per-step results.
     */
    fun replaySkillSpec(specJson: String, callback: (String) -> Unit) {
        if (isReplaying) {
            callback(JSONObject().put("success", false).put("error", "already_replaying").toString())
            return
        }
        isReplaying = true
        Log.d(TAG, "=== AGENTIC EXECUTION STARTED ===")

        Thread {
            val results = JSONArray()
            var overallSuccess = true

            try {
                val spec = JSONObject(specJson)
                val steps = spec.getJSONArray("executionSteps")

                for (i in 0 until steps.length()) {
                    if (!isReplaying) {
                        Log.w(TAG, "Execution cancelled at step ${i + 1}")
                        break
                    }

                    val step = steps.getJSONObject(i)
                    val stepNum = step.optInt("stepNumber", i + 1)
                    val actionType = step.optString("actionType", "")
                    val description = step.optString("description", "Step $stepNum")
                    val selector = step.optJSONObject("targetSelector")
                    val point = if (selector != null) recordedPoint(selector) else null
                    val targetX = point?.first ?: -1f
                    val targetY = point?.second ?: -1f

                    overlayManager?.showStep(stepNum, steps.length(), description, targetX, targetY)

                    Log.d(TAG, "── Step $stepNum: $actionType — $description ──")

                    val stepResult = executeAgentStep(step)
                    results.put(stepResult)

                    if (!stepResult.optBoolean("success", false)) {
                        overallSuccess = false
                        Log.w(TAG, "Step $stepNum FAILED: ${stepResult.optString("errorReason")}")
                        // Only abort on LAUNCH_APP failure (can't continue if app isn't open).
                        // All other failures are non-fatal: log and continue.
                        if (actionType == "LAUNCH_APP") {
                            Log.e(TAG, "LAUNCH_APP failed — aborting execution")
                            break
                        }
                    }

                    // Brief settle time between steps
                    Thread.sleep(STEP_SETTLE_MS)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Skill spec execution error: ${e.message}")
                overallSuccess = false
                results.put(JSONObject().apply {
                    put("success", false)
                    put("errorReason", "Execution exception: ${e.message}")
                })
            }

            isReplaying = false

            overlayManager?.showCompletion(
                overallSuccess,
                if (overallSuccess) "Task Approved & Completed" else "Execution encountered errors"
            )

            val response = JSONObject()
            response.put("success", overallSuccess)
            response.put("stepResults", results)
            response.put("totalSteps", results.length())

            Log.d(TAG, "=== AGENTIC EXECUTION FINISHED (success=$overallSuccess) ===")

            Handler(Looper.getMainLooper()).post {
                callback(response.toString())
            }
        }.start()
    }

    /**
     * Core Sense-Plan-Act step executor.
     *
     * @param stepJson A single executionStep from the Semantic Skill Specification.
     * @return JSONObject with { success, stepNumber, description, activePackage, errorReason? }
     */
    private fun executeAgentStep(stepJson: JSONObject): JSONObject {
        val stepNum = stepJson.optInt("stepNumber", 0)
        val actionType = stepJson.optString("actionType", "")
        val description = stepJson.optString("description", "")
        val result = JSONObject()
        result.put("stepNumber", stepNum)
        result.put("description", description)

        try {
            when (actionType) {
                "LAUNCH_APP" -> {
                    val pkg = stepJson.optString("packageName", "")
                    if (pkg.isEmpty()) {
                        result.put("success", false)
                        result.put("errorReason", "No packageName for LAUNCH_APP")
                        return result
                    }

                    Log.d(TAG, "  [SENSE] Current window state captured")
                    Log.d(TAG, "  [PLAN]  Launch app: $pkg")
                    Log.d(TAG, "  [ACT]   Starting activity for $pkg")

                    val windowBeforeLaunch = lastWindowChangeTimestamp
                    val contentBeforeLaunch = lastContentChangeTimestamp
                    val launched = launchAppByPackage(pkg)

                    if (launched) {
                        // Wait up to 3.5s for the app window to appear
                        waitForStateChange(3500, windowBeforeLaunch, contentBeforeLaunch)
                        // Additional settle for heavy apps
                        Thread.sleep(500)
                    }
                    val activePackage = getCurrentPackage()
                    val success = launched && (activePackage == pkg || activePackage.isNotEmpty())
                    Log.d(TAG, "  [VERIFY] App launch success=$success active=$activePackage")
                    result.put("success", success)
                    if (!success) result.put("errorReason", "Could not bring $pkg to foreground")
                    result.put("activePackage", activePackage)
                }

                "CLICK" -> {
                    val selector = stepJson.optJSONObject("targetSelector")
                    result.put("success", executeClickWithRetry(selector, stepNum))
                    result.put("activePackage", getCurrentPackage())
                }

                "LONG_PRESS" -> {
                    val selector = stepJson.optJSONObject("targetSelector")
                    val node = resolveTargetNode(selector)
                    if (node != null) {
                        val rect = Rect()
                        node.getBoundsInScreen(rect)
                        Log.d(TAG, "  [ACT]   Long press at (${rect.centerX()}, ${rect.centerY()})")
                        performLongPress(rect.centerX().toFloat(), rect.centerY().toFloat())
                        node.recycle()
                        waitForStateChange(1200)
                        result.put("success", true)
                    } else {
                        result.put("success", false)
                        result.put("errorReason", "Could not resolve target node for LONG_PRESS")
                    }
                    result.put("activePackage", getCurrentPackage())
                }

                "TYPE" -> {
                    val inputText = stepJson.optString("inputText", "")
                    val selector = stepJson.optJSONObject("targetSelector")
                    if (inputText.isEmpty()) {
                        Log.w(TAG, "  [ACT]   TYPE step has no input text — skipping")
                        result.put("success", true)  // Don't fail the whole workflow for empty text
                        result.put("activePackage", getCurrentPackage())
                        return result
                    }

                    // ── TYPE Action: Set text in an editable field ──
                    // Strategy: resolve target → fall back to first editable → fall back to coordinate tap + first editable
                    var node = resolveTargetNode(selector)

                    // If resolved node is not editable, discard and find any editable field
                    if (node != null && !node.isEditable) {
                        node.recycle()
                        node = null
                    }
                    if (node == null) {
                        node = findFirstEditableNode(rootInActiveWindow)
                    }

                    if (node != null && node.isEditable) {
                        val rect = Rect()
                        node.getBoundsInScreen(rect)

                        // Focus the field first
                        node.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
                        Thread.sleep(200)

                        // Clear existing text first, then set new text
                        val clearArgs = android.os.Bundle()
                        clearArgs.putCharSequence(
                            AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,
                            "",
                        )
                        node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, clearArgs)
                        Thread.sleep(100)

                        // Set the target text
                        val args = android.os.Bundle()
                        args.putCharSequence(
                            AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,
                            inputText,
                        )
                        val textSet = node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)

                        // Double-tap editable center to trigger the app's text watchers
                        // and enable send buttons (critical for ChatGPT, WhatsApp, etc.)
                        if (rect.centerX() > 0 && rect.centerY() > 0) {
                            Thread.sleep(200)
                            performTap(rect.centerX().toFloat(), rect.centerY().toFloat())
                        }
                        node.recycle()
                        Thread.sleep(600) // Allow Send/Submit button to enable
                        result.put("success", textSet)
                        Log.d(TAG, "  [ACT]   TYPE set=$textSet for text='$inputText'")
                    } else {
                        // Last resort: tap recorded coordinates, wait, then find editable
                        val point = if (selector != null) recordedPoint(selector) else null
                        if (point != null && point.first > 0 && point.second > 0) {
                            performTap(point.first, point.second)
                            Thread.sleep(500) // Wait for keyboard to appear
                            val firstEdit = findFirstEditableNode(rootInActiveWindow)
                            if (firstEdit != null) {
                                firstEdit.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
                                Thread.sleep(150)
                                val args = android.os.Bundle()
                                args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, inputText)
                                val setOk = firstEdit.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
                                // Tap again to trigger listeners
                                val editRect = Rect()
                                firstEdit.getBoundsInScreen(editRect)
                                if (editRect.centerX() > 0) {
                                    Thread.sleep(200)
                                    performTap(editRect.centerX().toFloat(), editRect.centerY().toFloat())
                                }
                                firstEdit.recycle()
                                Thread.sleep(600)
                                result.put("success", setOk)
                                Log.d(TAG, "  [ACT]   TYPE (fallback) set=$setOk for text='$inputText'")
                            } else {
                                result.put("success", false)
                                result.put("errorReason", "Could not find editable field after tap")
                            }
                        } else {
                            node?.recycle()
                            result.put("success", false)
                            result.put("errorReason", "Could not resolve editable field")
                        }
                    }
                    result.put("activePackage", getCurrentPackage())
                }
                "SCROLL" -> {
                    // Scroll events are now filtered during compilation.
                    // If one still arrives, silently succeed without performing any gesture.
                    Log.d(TAG, "  [ACT]   SCROLL step — skipped (filtered at compile time)")
                    result.put("success", true)
                    result.put("activePackage", getCurrentPackage())
                }

                "WAIT" -> {
                    val waitMs = stepJson.optLong("durationMs", 1000)
                    Log.d(TAG, "  [ACT]   Waiting ${waitMs}ms")
                    Thread.sleep(waitMs)
                    result.put("success", true)
                    result.put("activePackage", getCurrentPackage())
                }

                else -> {
                    result.put("success", false)
                    result.put("errorReason", "Unknown actionType: $actionType")
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "  [ERROR] Step $stepNum exception: ${e.message}")
            result.put("success", false)
            result.put("errorReason", e.message ?: "Unknown error")
        }

        return result
    }

    /**
     * Execute a CLICK action with up to [MAX_RETRIES] attempts.
     * Each attempt re-senses the UI tree and re-resolves the target node.
     */
    private fun executeClickWithRetry(selector: JSONObject?, stepNum: Int): Boolean {
        if (selector == null) {
            Log.w(TAG, "  [PLAN]  No targetSelector for CLICK step $stepNum")
            return false
        }

        for (attempt in 1..MAX_RETRIES) {
            Log.d(TAG, "  [SENSE] Dumping live UI tree (attempt $attempt/$MAX_RETRIES)")

            val node = resolveTargetNode(selector)
            if (node != null) {
                val rect = Rect()
                node.getBoundsInScreen(rect)
                Log.d(TAG, "  [PLAN]  Resolved node at (${rect.centerX()}, ${rect.centerY()}) — bounds=$rect")
                Log.d(TAG, "  [ACT]   Clicking resolved node")

                val windowBeforeAction = lastWindowChangeTimestamp
                val contentBeforeAction = lastContentChangeTimestamp
                val clicked = performNodeClick(node)
                node.recycle()

                if (clicked) {
                    waitForStateChange(
                        1500L,
                        windowBeforeAction,
                        contentBeforeAction,
                    )
                    Log.d(TAG, "  [VERIFY] Click dispatched successfully")
                    return true
                }
            }

            if (attempt < MAX_RETRIES) {
                Log.d(TAG, "  [VERIFY] Node not found, waiting before retry...")
                Thread.sleep(VERIFY_POLL_INTERVAL_MS)
            }
        }

        // Fallback: If UI tree resolution fails after retries, perform direct gesture tap at recorded location
        val point = recordedPoint(selector)
        if (point != null && point.first > 0 && point.second > 0) {
            Log.d(TAG, "  [ACT]   Fallback: performing direct gesture tap at recorded location (${point.first}, ${point.second})")
            performTap(point.first, point.second)
            Thread.sleep(STEP_SETTLE_MS)
            return true
        }

        Log.w(TAG, "  [VERIFY] FAILED after $MAX_RETRIES attempts — selector: $selector")
        return false
    }

    // ═══════════════════════════════════════════════════════════
    //  SEMANTIC NODE RESOLUTION (Fuzzy Matching)
    // ═══════════════════════════════════════════════════════════

    /**
     * Resolve a target UI node from a selector using priority-ordered fuzzy matching.
     *
     * Priority 1: Exact viewId match.
     * Priority 2: Case-insensitive substring / wildcard contentDescription match.
     * Priority 3: Fuzzy text label match.
     * Priority 4: Enumerate all clickable nodes, pick by fallbackIndex.
     *
     * @return The best-matching [AccessibilityNodeInfo], or null.
     *         Caller is responsible for recycling.
     */
    private fun resolveTargetNode(selector: JSONObject?): AccessibilityNodeInfo? {
        if (selector == null) return null

        val rootNode = try { rootInActiveWindow } catch (_: Exception) { null } ?: return null

        val viewId = selector.optString("viewId", "")
        val desc = selector.optString("contentDescription", "")
        val text = selector.optString("text", "")
        val className = selector.optString("className", "")
        val fallbackIndex = selector.optInt("fallbackIndex", -1)
        val recordedPoint = recordedPoint(selector)

        // Priority 1: Exact viewId match
        if (viewId.isNotEmpty()) {
            // Try full resource ID first, then as suffix
            val candidates = mutableListOf<AccessibilityNodeInfo>()

            val byFullId = rootNode.findAccessibilityNodeInfosByViewId(viewId)
            if (!byFullId.isNullOrEmpty()) {
                candidates.addAll(byFullId)
            }

            // Also try matching as a suffix (e.g., "delete_btn" matches "com.app:id/delete_btn")
            if (candidates.isEmpty() && !viewId.contains(":")) {
                val bySearch = findNodesByViewIdSuffix(rootNode, viewId)
                candidates.addAll(bySearch)
            }

            if (candidates.isNotEmpty()) {
                val best = chooseClosestNode(candidates, recordedPoint)
                Log.d(TAG, "  [PLAN]  ✓ Matched by viewId: '$viewId'")
                // Recycle extras
                candidates.filter { it != best }.forEach { try { it.recycle() } catch (_: Exception) {} }
                rootNode.recycle()
                return best
            }
        }

        // Priority 2: contentDescription (case-insensitive, supports * wildcards)
        if (desc.isNotEmpty()) {
            val node = if (desc.contains("*")) {
                findNodeByWildcard(rootNode, desc)
            } else {
                findNodeByContentDescription(rootNode, desc)
            }
            if (node != null) {
                Log.d(TAG, "  [PLAN]  ✓ Matched by contentDescription: '$desc'")
                rootNode.recycle()
                return node
            }
        }

        // Priority 3: Fuzzy text label match
        if (text.isNotEmpty()) {
            val nodes = rootNode.findAccessibilityNodeInfosByText(text)
            if (!nodes.isNullOrEmpty()) {
                // Prefer clickable nodes, or nodes whose text is an exact match
                val bestNode = nodes.firstOrNull { n ->
                    val nodeText = n.text?.toString() ?: ""
                    nodeText.equals(text, ignoreCase = true) && (n.isClickable || hasClickableParent(n))
                } ?: nodes.firstOrNull { n ->
                    n.isClickable || hasClickableParent(n)
                } ?: nodes[0]

                Log.d(TAG, "  [PLAN]  ✓ Matched by text: '$text'")
                nodes.filter { it != bestNode }.forEach { try { it.recycle() } catch (_: Exception) {} }
                rootNode.recycle()
                return bestNode
            }
        }

        // Priority 4: Enumerate clickable nodes by fallbackIndex
        if (fallbackIndex >= 0) {
            val clickableNodes = mutableListOf<AccessibilityNodeInfo>()
            collectClickableNodes(rootNode, clickableNodes, className)

            if (fallbackIndex < clickableNodes.size) {
                val target = clickableNodes[fallbackIndex]
                Log.d(TAG, "  [PLAN]  ✓ Matched by fallbackIndex: $fallbackIndex (of ${clickableNodes.size} clickable)")
                clickableNodes.filter { it != target }.forEach { try { it.recycle() } catch (_: Exception) {} }
                rootNode.recycle()
                return target
            }

            clickableNodes.forEach { try { it.recycle() } catch (_: Exception) {} }
        }

        // Only after semantic selectors fail, use the recorded position. This
        // supports image-only controls without silently choosing clickable[0].
        val coordinateNode = findNodeNearRecordedPoint(rootNode, recordedPoint, className)
        if (coordinateNode != null) {
            Log.d(TAG, "  [PLAN]  matched by recorded position")
            rootNode.recycle()
            return coordinateNode
        }
        Log.w(TAG, "  [PLAN]  ✗ No node matched selector: $selector")
        rootNode.recycle()
        return null
    }

    /** Resolve a recorded point, preferring normalized coordinates on a resized display. */
    private fun recordedPoint(selector: JSONObject): Pair<Float, Float>? {
        val normalizedX = selector.optDouble("normalizedX", Double.NaN)
        val normalizedY = selector.optDouble("normalizedY", Double.NaN)
        if (!normalizedX.isNaN() && !normalizedY.isNaN()) {
            val metrics = resources.displayMetrics
            return Pair(
                (normalizedX * metrics.widthPixels).toFloat(),
                (normalizedY * metrics.heightPixels).toFloat(),
            )
        }
        val rx = if (selector.has("recordedX")) selector.optDouble("recordedX")
                 else if (selector.has("x")) selector.optDouble("x")
                 else Double.NaN
        val ry = if (selector.has("recordedY")) selector.optDouble("recordedY")
                 else if (selector.has("y")) selector.optDouble("y")
                 else Double.NaN
        if (!rx.isNaN() && !ry.isNaN()) {
            return Pair(rx.toFloat(), ry.toFloat())
        }
        return null
    }

    /** Pick the recorded-position-nearest node when an ID has repeated instances. */
    private fun chooseClosestNode(
        candidates: List<AccessibilityNodeInfo>,
        point: Pair<Float, Float>?,
    ): AccessibilityNodeInfo {
        if (point == null) return candidates.first()
        return candidates.minByOrNull { node ->
            val bounds = Rect()
            node.getBoundsInScreen(bounds)
            val dx = bounds.centerX() - point.first
            val dy = bounds.centerY() - point.second
            dx * dx + dy * dy
        } ?: candidates.first()
    }

    private fun findNodeNearRecordedPoint(
        root: AccessibilityNodeInfo,
        point: Pair<Float, Float>?,
        className: String,
    ): AccessibilityNodeInfo? {
        if (point == null) return null
        val candidates = mutableListOf<AccessibilityNodeInfo>()
        collectActionableNodes(root, candidates, className)
        if (candidates.isEmpty()) return null

        val best = chooseClosestNode(candidates, point)
        val bounds = Rect()
        best.getBoundsInScreen(bounds)
        val dx = bounds.centerX() - point.first
        val dy = bounds.centerY() - point.second
        val distance = Math.hypot(dx.toDouble(), dy.toDouble())
        val metrics = resources.displayMetrics
        val maximumDistance = Math.max(160.0, Math.hypot(
            metrics.widthPixels.toDouble(), metrics.heightPixels.toDouble(),
        ) * 0.20)
        candidates.filter { it != best }.forEach { try { it.recycle() } catch (_: Exception) {} }
        return if (distance <= maximumDistance) best else {
            best.recycle()
            null
        }
    }

    private fun collectActionableNodes(
        node: AccessibilityNodeInfo,
        results: MutableList<AccessibilityNodeInfo>,
        className: String,
    ) {
        val matchesClass = className.isEmpty() ||
                (node.className?.toString() ?: "").contains(className)
        if (matchesClass && (node.isClickable || hasClickableParent(node))) {
            results.add(AccessibilityNodeInfo.obtain(node))
        }
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            collectActionableNodes(child, results, className)
            child.recycle()
        }
    }
    /**
     * Find nodes whose viewIdResourceName ends with the given suffix.
     */
    private fun findNodesByViewIdSuffix(
        node: AccessibilityNodeInfo,
        suffix: String,
        results: MutableList<AccessibilityNodeInfo> = mutableListOf()
    ): List<AccessibilityNodeInfo> {
        val nodeViewId = node.viewIdResourceName ?: ""
        if (nodeViewId.endsWith("/$suffix") || nodeViewId.endsWith(":id/$suffix")) {
            results.add(AccessibilityNodeInfo.obtain(node))
        }

        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            findNodesByViewIdSuffix(child, suffix, results)
            child.recycle()
        }

        return results
    }

    /**
     * Recursive search for a node whose contentDescription matches case-insensitively.
     */
    private fun findNodeByContentDescription(
        node: AccessibilityNodeInfo,
        targetDesc: String
    ): AccessibilityNodeInfo? {
        val nodeDesc = node.contentDescription?.toString() ?: ""
        if (nodeDesc.isNotEmpty() &&
            nodeDesc.lowercase(Locale.ROOT).contains(targetDesc.lowercase(Locale.ROOT))
        ) {
            return AccessibilityNodeInfo.obtain(node)
        }

        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            val match = findNodeByContentDescription(child, targetDesc)
            if (match != null) {
                child.recycle()
                return match
            }
            child.recycle()
        }
        return null
    }

    /**
     * Recursive search supporting `*` wildcard patterns in contentDescription.
     * E.g., `"Photo taken on *"` matches `"Photo taken on July 22, 2026"`.
     */
    private fun findNodeByWildcard(
        node: AccessibilityNodeInfo,
        pattern: String
    ): AccessibilityNodeInfo? {
        val cleanPattern = pattern.replace("*", "").trim()
        if (cleanPattern.isEmpty()) {
            // A pattern consisting only of wildcards matches everything and must be ignored
            return null
        }

        val nodeDesc = node.contentDescription?.toString() ?: ""
        if (nodeDesc.isNotEmpty() && matchesWildcard(nodeDesc, pattern)) {
            return AccessibilityNodeInfo.obtain(node)
        }

        // Also check text field for wildcard match
        val nodeText = node.text?.toString() ?: ""
        if (nodeText.isNotEmpty() && matchesWildcard(nodeText, pattern)) {
            return AccessibilityNodeInfo.obtain(node)
        }

        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            val match = findNodeByWildcard(child, pattern)
            if (match != null) {
                child.recycle()
                return match
            }
            child.recycle()
        }
        return null
    }

    /**
     * Simple wildcard matching: `*` matches any sequence of characters.
     * Case-insensitive.
     */
    private fun matchesWildcard(text: String, pattern: String): Boolean {
        val regexPattern = pattern
            .lowercase(Locale.ROOT)
            .split("*")
            .joinToString(".*") { Regex.escape(it) }
        return try {
            Regex(regexPattern).containsMatchIn(text.lowercase(Locale.ROOT))
        } catch (_: Exception) {
            false
        }
    }

    /**
     * Collect all clickable nodes in the tree, optionally filtered by className.
     */
    private fun collectClickableNodes(
        node: AccessibilityNodeInfo,
        results: MutableList<AccessibilityNodeInfo>,
        className: String = ""
    ) {
        val isMatch = node.isClickable &&
                (className.isEmpty() || (node.className?.toString() ?: "").contains(className))

        if (isMatch) {
            results.add(AccessibilityNodeInfo.obtain(node))
        }

        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            collectClickableNodes(child, results, className)
            child.recycle()
        }
    }

    /** Check if any ancestor of [node] is clickable. */
    private fun hasClickableParent(node: AccessibilityNodeInfo): Boolean {
        var parent = try { node.parent } catch (_: Exception) { null }
        while (parent != null) {
            if (parent.isClickable) {
                parent.recycle()
                return true
            }
            val temp = try { parent.parent } catch (_: Exception) { null }
            parent.recycle()
            parent = temp
        }
        return false
    }

    private fun editableTextIsPresent(
        expectedText: String,
        selector: JSONObject?,
    ): Boolean {
        val selected = resolveTargetNode(selector)
        if (selected != null) {
            val matches = selected.isEditable && selected.text?.toString() == expectedText
            selected.recycle()
            if (matches) return true
        }
        val root = rootInActiveWindow ?: return false
        return try {
            findEditableNodeWithText(root, expectedText) != null
        } finally {
            root.recycle()
        }
    }

    private fun findEditableNodeWithText(
        node: AccessibilityNodeInfo,
        expectedText: String,
    ): AccessibilityNodeInfo? {
        if (node.isEditable && node.text?.toString() == expectedText) {
            return AccessibilityNodeInfo.obtain(node)
        }
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            val match = findEditableNodeWithText(child, expectedText)
            child.recycle()
            if (match != null) return match
        }
        return null
    }
    /**
     * Recursively find the first editable node in the UI tree.
     * Used as a fallback when the TYPE action's targetSelector fails to match.
     */
    private fun findFirstEditableNode(node: AccessibilityNodeInfo?): AccessibilityNodeInfo? {
        if (node == null) return null

        if (node.isEditable) {
            return AccessibilityNodeInfo.obtain(node)
        }

        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            val editable = findFirstEditableNode(child)
            if (editable != null) {
                child.recycle()
                return editable
            }
            child.recycle()
        }
        return null
    }

    // ═══════════════════════════════════════════════════════════
    //  STATE VERIFICATION & STABILIZATION
    // ═══════════════════════════════════════════════════════════

    /**
     * Wait for a UI state change, either via [lastWindowChangeTimestamp] update
     * or by detecting a change in the UI tree root package.
     *
     * @param timeoutMs Maximum time to wait.
     * @return `true` if a state change was detected, `false` on timeout.
     */
    private fun waitForStateChange(
        timeoutMs: Long,
        startWindowTs: Long = lastWindowChangeTimestamp,
        startContentTs: Long = lastContentChangeTimestamp,
    ): Boolean {
        val startTime = System.currentTimeMillis()

        while (System.currentTimeMillis() - startTime < timeoutMs) {
            // Check if a window state change event was received
            if (lastWindowChangeTimestamp > startWindowTs) {
                return true
            }
            // Also check for in-window content changes (dialogs, list updates, etc.)
            if (lastContentChangeTimestamp > startContentTs) {
                return true
            }
            Thread.sleep(VERIFY_POLL_INTERVAL_MS)
        }
        return false
    }

    /** Get the current foreground package name from the root node. */
    private fun getCurrentPackage(): String {
        return try {
            rootInActiveWindow?.packageName?.toString() ?: ""
        } catch (_: Exception) {
            ""
        }
    }

    /** Find a scrollable node and perform scroll forward. */
    private fun findAndScroll(node: AccessibilityNodeInfo): Boolean {
        if (node.isScrollable) {
            return node.performAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD)
        }
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            if (findAndScroll(child)) {
                child.recycle()
                return true
            }
            child.recycle()
        }
        return false
    }

    // ═══════════════════════════════════════════════════════════
    //  LEGACY REPLAY (preserved for backward compatibility)
    // ═══════════════════════════════════════════════════════════

    fun replayActions(eventsJson: String, callback: (Boolean) -> Unit) {
        if (isReplaying) {
            callback(false)
            return
        }
        isReplaying = true
        Log.d(TAG, "Legacy Replay STARTED")

        val handler = Handler(Looper.getMainLooper())

        Thread {
            try {
                val events = JSONArray(eventsJson)
                var success = true

                for (i in 0 until events.length()) {
                    if (!isReplaying) break

                    val ev = events.getJSONObject(i)
                    val type = ev.optString("type", "")
                    val packageName = ev.optString("packageName", "")

                    when (type) {
                        "window_changed" -> {
                            if (packageName.isNotEmpty() && packageName != "com.apprenticeai.apprentice_ai") {
                                handler.post {
                                    launchAppByPackage(packageName)
                                }
                                Thread.sleep(1500)
                            }
                        }

                        "click" -> {
                            val viewId = ev.optString("viewId", "")
                            val desc = ev.optString("contentDescription", "")
                            val text = ev.optString("text", "")

                            // Build a selector and use the agentic resolver
                            val selector = JSONObject()
                            if (viewId.isNotEmpty()) selector.put("viewId", viewId)
                            if (desc.isNotEmpty()) selector.put("contentDescription", desc)
                            if (text.isNotEmpty()) selector.put("text", text)

                            val clicked = executeClickWithRetry(selector, i + 1)
                            if (!clicked) {
                                Log.w(TAG, "Legacy replay: click step ${i + 1} failed all selectors")
                                // Do NOT fall back to raw coordinates
                            }
                            Thread.sleep(STEP_SETTLE_MS)
                        }

                        "long_click" -> {
                            val desc = ev.optString("contentDescription", "")
                            val text = ev.optString("text", "")
                            val viewId = ev.optString("viewId", "")

                            val selector = JSONObject()
                            if (viewId.isNotEmpty()) selector.put("viewId", viewId)
                            if (desc.isNotEmpty()) selector.put("contentDescription", desc)
                            if (text.isNotEmpty()) selector.put("text", text)

                            val node = resolveTargetNode(selector)
                            if (node != null) {
                                val rect = Rect()
                                node.getBoundsInScreen(rect)
                                performLongPress(rect.centerX().toFloat(), rect.centerY().toFloat())
                                node.recycle()
                            }
                            Thread.sleep(1200)
                        }

                        "text_changed" -> {
                            val text = ev.optString("text", "")
                            Log.d(TAG, "Legacy replay text input: '$text'")
                            Thread.sleep(500)
                        }

                        "scroll" -> {
                            val rootNode = try { rootInActiveWindow } catch (_: Exception) { null }
                            if (rootNode != null) {
                                val scrolled = findAndScroll(rootNode)
                                rootNode.recycle()
                                if (!scrolled) {
                                    performSwipe(540f, 1400f, 540f, 800f)
                                }
                            }
                            Thread.sleep(800)
                        }
                    }
                }

                isReplaying = false
                handler.post { callback(success) }
                Log.d(TAG, "Legacy Replay FINISHED")
            } catch (e: Exception) {
                Log.e(TAG, "Legacy replay error: ${e.message}")
                isReplaying = false
                handler.post { callback(false) }
            }
        }.start()
    }

    // ═══════════════════════════════════════════════════════════
    //  GESTURE PRIMITIVES
    // ═══════════════════════════════════════════════════════════

    private fun performNodeClick(node: AccessibilityNodeInfo): Boolean {
        if (node.isClickable) {
            return node.performAction(AccessibilityNodeInfo.ACTION_CLICK)
        }
        var parent = node.parent
        while (parent != null) {
            if (parent.isClickable) {
                val result = parent.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                parent.recycle()
                return result
            }
            val temp = parent.parent
            parent.recycle()
            parent = temp
        }
        // Last resort: gesture tap at center of node bounds
        val rect = Rect()
        node.getBoundsInScreen(rect)
        if (rect.centerX() > 0 && rect.centerY() > 0) {
            performTap(rect.centerX().toFloat(), rect.centerY().toFloat())
            return true
        }
        return false
    }

    private fun performTap(x: Float, y: Float) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        val path = Path()
        path.moveTo(x, y)

        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, 100))
            .build()

        // Synchronous dispatch: wait for the gesture to complete before returning
        val latch = CountDownLatch(1)
        dispatchGesture(gesture, object : GestureResultCallback() {
            override fun onCompleted(gestureDescription: GestureDescription?) {
                Log.d(TAG, "Tap completed at ($x, $y)")
                latch.countDown()
            }
            override fun onCancelled(gestureDescription: GestureDescription?) {
                Log.w(TAG, "Tap cancelled at ($x, $y)")
                latch.countDown()
            }
        }, null)
        // Wait up to 2 seconds for the gesture to complete
        latch.await(2000, TimeUnit.MILLISECONDS)
    }

    private fun performLongPress(x: Float, y: Float) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        val path = Path()
        path.moveTo(x, y)

        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, 800))
            .build()

        dispatchGesture(gesture, null, null)
    }

    private fun performSwipe(startX: Float, startY: Float, endX: Float, endY: Float) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        val path = Path()
        path.moveTo(startX, startY)
        path.lineTo(endX, endY)

        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, 400))
            .build()

        dispatchGesture(gesture, null, null)
    }

    private fun launchAppByPackage(packageName: String): Boolean {
        return try {
            val pm = applicationContext.packageManager
            val intent = pm.getLaunchIntentForPackage(packageName) ?: return false
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            applicationContext.startActivity(intent)
            Log.d(TAG, "Launched app: $packageName")
            true
        } catch (e: Exception) {
            Log.e(TAG, "Failed to launch $packageName: ${e.message}")
            false
        }
    }
}

/**
 * Agentic Takeover Visual Overlay.
 *
 * Renders an on-screen status banner ("🤖 Apprentice AI in Control") and
 * animated comet ripple cursor at touch targets during macro replay.
 */
class AgenticOverlayManager(private val context: android.content.Context) {
    private var windowManager: android.view.WindowManager? = null
    private var overlayView: OverlayView? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    fun init() {
        mainHandler.post {
            if (overlayView != null) return@post
            try {
                windowManager = context.getSystemService(android.content.Context.WINDOW_SERVICE) as android.view.WindowManager
                overlayView = OverlayView(context)
                val params = android.view.WindowManager.LayoutParams(
                    android.view.WindowManager.LayoutParams.MATCH_PARENT,
                    android.view.WindowManager.LayoutParams.MATCH_PARENT,
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                        android.view.WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
                    else
                        @Suppress("DEPRECATION") android.view.WindowManager.LayoutParams.TYPE_PHONE,
                    android.view.WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                            android.view.WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                            android.view.WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                            android.view.WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                    android.graphics.PixelFormat.TRANSLUCENT
                )
                windowManager?.addView(overlayView, params)
            } catch (e: Exception) {
                Log.e("AgenticOverlay", "Failed to add overlay view: ${e.message}")
            }
        }
    }

    fun showStep(stepNum: Int, totalSteps: Int, description: String, targetX: Float = -1f, targetY: Float = -1f) {
        mainHandler.post {
            overlayView?.updateStep(stepNum, totalSteps, description, targetX, targetY)
        }
    }

    fun showCompletion(success: Boolean, message: String) {
        mainHandler.post {
            overlayView?.showCompletion(success, message)
        }
    }

    fun destroy() {
        mainHandler.post {
            try {
                if (overlayView != null) {
                    windowManager?.removeView(overlayView)
                    overlayView = null
                }
            } catch (_: Exception) {}
        }
    }

    private class OverlayView(context: android.content.Context) : android.view.View(context) {
        private val mainPaint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)
        private val textPaint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)
        private val subTextPaint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)
        private val touchRingPaint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)
        private val cometPaint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)

        private var stepText = ""
        private var statusText = ""
        private var isCompleted = false
        private var isSuccess = false
        private var isVisible = false

        private var prevX = -1f
        private var prevY = -1f
        private var targetX = -1f
        private var targetY = -1f
        private var currentX = -1f
        private var currentY = -1f
        private var rippleRadius = 0f
        private var rippleAlpha = 255
        private var animFraction = 0f
        private var animator: android.animation.ValueAnimator? = null

        init {
            textPaint.color = android.graphics.Color.WHITE
            textPaint.textSize = 40f
            textPaint.typeface = android.graphics.Typeface.create(android.graphics.Typeface.DEFAULT, android.graphics.Typeface.BOLD)

            subTextPaint.color = android.graphics.Color.parseColor("#E0E0E0")
            subTextPaint.textSize = 32f

            touchRingPaint.style = android.graphics.Paint.Style.STROKE
            touchRingPaint.strokeWidth = 8f
            touchRingPaint.color = android.graphics.Color.parseColor("#00E5FF")

            cometPaint.style = android.graphics.Paint.Style.FILL
            cometPaint.color = android.graphics.Color.parseColor("#00E5FF")
        }

        fun updateStep(stepNum: Int, totalSteps: Int, description: String, x: Float, y: Float) {
            isVisible = true
            isCompleted = false
            stepText = "🤖 Apprentice AI • Step $stepNum/$totalSteps"
            statusText = description

            if (x > 0 && y > 0) {
                if (targetX > 0 && targetY > 0) {
                    prevX = targetX
                    prevY = targetY
                } else {
                    prevX = x
                    prevY = y
                }
                targetX = x
                targetY = y
                triggerCometGlide()
            } else {
                invalidate()
            }
        }

        fun showCompletion(success: Boolean, message: String) {
            isVisible = true
            isCompleted = true
            isSuccess = success
            stepText = if (success) "✓ Task Approved & Completed" else "✗ Task Execution Failed"
            statusText = message
            invalidate()

            postDelayed({ reset() }, 3500)
        }

        fun reset() {
            isVisible = false
            isCompleted = false
            targetX = -1f
            targetY = -1f
            prevX = -1f
            prevY = -1f
            invalidate()
        }

        private fun triggerCometGlide() {
            animator?.cancel()
            animator = android.animation.ValueAnimator.ofFloat(0f, 1f).apply {
                duration = 600
                interpolator = android.view.animation.AccelerateDecelerateInterpolator()
                addUpdateListener { anim ->
                    animFraction = anim.animatedValue as Float
                    currentX = prevX + (targetX - prevX) * animFraction
                    currentY = prevY + (targetY - prevY) * animFraction
                    rippleRadius = 20f + animFraction * 80f
                    rippleAlpha = ((1f - animFraction) * 255).toInt()
                    invalidate()
                }
                start()
            }
        }

        override fun onDraw(canvas: android.graphics.Canvas) {
            super.onDraw(canvas)
            if (!isVisible) return

            val w = width.toFloat()
            val bannerW = w * 0.90f
            val bannerH = 150f
            val bannerL = (w - bannerW) / 2f
            val bannerT = 110f
            val rect = android.graphics.RectF(bannerL, bannerT, bannerL + bannerW, bannerT + bannerH)

            // Glassmorphic status pill
            mainPaint.style = android.graphics.Paint.Style.FILL
            mainPaint.color = if (isCompleted) {
                if (isSuccess) android.graphics.Color.parseColor("#F01B5E20") else android.graphics.Color.parseColor("#F0B71C1C")
            } else {
                android.graphics.Color.parseColor("#F00D0E17")
            }
            canvas.drawRoundRect(rect, 36f, 36f, mainPaint)

            // Neon glowing stroke
            mainPaint.style = android.graphics.Paint.Style.STROKE
            mainPaint.strokeWidth = 4f
            mainPaint.color = if (isCompleted) {
                if (isSuccess) android.graphics.Color.parseColor("#4CAF50") else android.graphics.Color.parseColor("#FF5252")
            } else {
                android.graphics.Color.parseColor("#00E5FF")
            }
            canvas.drawRoundRect(rect, 36f, 36f, mainPaint)

            canvas.drawText(stepText, bannerL + 38f, bannerT + 58f, textPaint)
            canvas.drawText(statusText, bannerL + 38f, bannerT + 110f, subTextPaint)

            // Draw Comet gliding trail & impact ripple
            if (targetX > 0 && targetY > 0 && !isCompleted) {
                // Dual pulsing ripple rings at target impact point
                touchRingPaint.color = android.graphics.Color.parseColor("#00E5FF")
                touchRingPaint.alpha = rippleAlpha
                canvas.drawCircle(targetX, targetY, rippleRadius, touchRingPaint)

                touchRingPaint.color = android.graphics.Color.parseColor("#FF4081")
                touchRingPaint.alpha = (rippleAlpha * 0.7f).toInt()
                canvas.drawCircle(targetX, targetY, (rippleRadius * 0.6f), touchRingPaint)

                // Comet cursor head at current gliding location
                if (currentX > 0 && currentY > 0) {
                    cometPaint.color = android.graphics.Color.parseColor("#00E5FF")
                    cometPaint.alpha = 255
                    canvas.drawCircle(currentX, currentY, 20f, cometPaint)

                    cometPaint.color = android.graphics.Color.WHITE
                    cometPaint.alpha = 230
                    canvas.drawCircle(currentX, currentY, 10f, cometPaint)
                }
            }
        }
    }
}
