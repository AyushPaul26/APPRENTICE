package com.apprenticeai.apprentice_ai

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.util.DisplayMetrics
import android.util.Log
import android.view.WindowManager
import java.io.File
import java.io.FileOutputStream

/**
 * Foreground Service that manages a MediaProjection-based screen capture pipeline.
 *
 * Uses a VirtualDisplay backed by an ImageReader to capture frames on a dedicated
 * HandlerThread so UI rendering remains smooth.
 *
 * Lifecycle:
 *   1. Flutter calls startScreenCapture → MainActivity obtains MediaProjection permission
 *   2. MainActivity starts this service with the resultCode + data Intent extras
 *   3. This service creates VirtualDisplay + ImageReader, captures frames on demand
 *   4. Flutter calls stopScreenCapture → MainActivity stops this service
 */
class ScreenCaptureService : Service() {

    companion object {
        private const val TAG = "ScreenCaptureSvc"
        private const val CHANNEL_ID = "apprentice_screen_capture"
        private const val NOTIFICATION_ID = 2001

        /** Static reference so AccessibilityService can grab frames synchronously. */
        var instance: ScreenCaptureService? = null
            private set

        /** All frame paths saved during this capture session. */
        val capturedFramePaths = mutableListOf<String>()
    }

    private var mediaProjection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null

    private var captureThread: HandlerThread? = null
    private var captureHandler: Handler? = null

    private var screenWidth = 1080
    private var screenHeight = 1920
    private var screenDensity = 1

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        createNotificationChannel()
        promoteToForeground()

        // Resolve real screen metrics
        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        wm.defaultDisplay.getRealMetrics(metrics)
        screenWidth = metrics.widthPixels
        screenHeight = metrics.heightPixels
        screenDensity = metrics.densityDpi

        // Prepare capture output directory
        val framesDir = File(filesDir, "captured_frames")
        if (!framesDir.exists()) framesDir.mkdirs()

        // Start background handler thread for image processing
        captureThread = HandlerThread("ScreenCaptureThread").also { it.start() }
        captureHandler = Handler(captureThread!!.looper)

        Log.d(TAG, "Service created — screen ${screenWidth}x${screenHeight} @ $screenDensity dpi")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        promoteToForeground()

        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }

        val resultCode = intent.getIntExtra("resultCode", -1)
        val data: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra("data", Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra("data")
        }

        if (data == null) {
            Log.e(TAG, "No projection data — stopping")
            stopSelf()
            return START_NOT_STICKY
        }

        capturedFramePaths.clear()
        setupMediaProjection(resultCode, data)
        return START_NOT_STICKY
    }

    private fun promoteToForeground() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                buildNotification(),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
            )
        } else {
            startForeground(NOTIFICATION_ID, buildNotification())
        }
    }

    // ─────────────────────────────────────────────────
    // MediaProjection + VirtualDisplay + ImageReader
    // ─────────────────────────────────────────────────

    private fun setupMediaProjection(resultCode: Int, data: Intent) {
        val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager

        try {
            mediaProjection = mpm.getMediaProjection(resultCode, data)
            if (mediaProjection == null) {
                Log.e(TAG, "Failed to obtain MediaProjection")
                stopSelf()
                return
            }

            mediaProjection?.registerCallback(object : MediaProjection.Callback() {
                override fun onStop() {
                    Log.d(TAG, "MediaProjection stopped by system")
                }
            }, captureHandler)

            // Use half resolution for performance — plenty for AI analysis
            val captureWidth = screenWidth / 2
            val captureHeight = screenHeight / 2

            imageReader = ImageReader.newInstance(
                captureWidth, captureHeight,
                PixelFormat.RGBA_8888, 2
            )

            virtualDisplay = mediaProjection!!.createVirtualDisplay(
                "ApprenticeCapture",
                captureWidth, captureHeight, screenDensity,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
                imageReader!!.surface,
                null, captureHandler
            )

            Log.d(TAG, "MediaProjection started — capturing at ${captureWidth}x${captureHeight}")
        } catch (e: SecurityException) {
            Log.w(TAG, "SecurityException in setupMediaProjection: ${e.message}")
            stopSelf()
        } catch (e: IllegalArgumentException) {
            Log.w(TAG, "IllegalArgumentException in setupMediaProjection: ${e.message}")
            stopSelf()
        } catch (e: Exception) {
            Log.e(TAG, "Exception in setupMediaProjection: ${e.message}")
            stopSelf()
        }
    }

    /**
     * Grab the latest frame from the ImageReader, save it to disk as JPEG,
     * and return the absolute file path.
     *
     * Called from AccessibilityService on each user interaction event.
     * Non-blocking: closes image immediately and offloads disk I/O to captureHandler.
     *
     * Returns null if no frame is available or capture is not active.
     */
    fun captureCurrentFrame(): String? {
        val reader = imageReader ?: return null

        val image = try {
            reader.acquireLatestImage()
        } catch (e: Exception) {
            Log.w(TAG, "acquireLatestImage failed: ${e.message}")
            null
        } ?: return null

        val timestamp = System.currentTimeMillis()
        val file = File(File(filesDir, "captured_frames"), "frame_$timestamp.jpg")
        val path = file.absolutePath

        val planes = image.planes
        val buffer = planes[0].buffer
        val pixelStride = planes[0].pixelStride
        val rowStride = planes[0].rowStride
        val rowPadding = rowStride - pixelStride * image.width

        val bitmap = Bitmap.createBitmap(
            image.width + rowPadding / pixelStride,
            image.height,
            Bitmap.Config.ARGB_8888
        )
        bitmap.copyPixelsFromBuffer(buffer)
        image.close() // Close immediately on caller thread

        captureHandler?.post {
            try {
                val cropped = Bitmap.createBitmap(bitmap, 0, 0, image.width, image.height)
                FileOutputStream(file).use { fos ->
                    cropped.compress(Bitmap.CompressFormat.JPEG, 60, fos)
                }
                if (cropped !== bitmap) bitmap.recycle()
                cropped.recycle()
                capturedFramePaths.add(path)
                Log.d(TAG, "Frame saved asynchronously: $path")
            } catch (e: Exception) {
                Log.w(TAG, "Frame save failed: ${e.message}")
            }
        }

        return path
    }

    // ─────────────────────────────────────────────────
    // Cleanup
    // ─────────────────────────────────────────────────

    fun stopCapture() {
        virtualDisplay?.release()
        virtualDisplay = null

        imageReader?.close()
        imageReader = null

        mediaProjection?.stop()
        mediaProjection = null

        Log.d(TAG, "Capture stopped — ${capturedFramePaths.size} frames saved")
    }

    override fun onDestroy() {
        stopCapture()
        captureThread?.quitSafely()
        captureThread = null
        captureHandler = null
        instance = null
        super.onDestroy()
        Log.d(TAG, "Service destroyed")
    }

    // ─────────────────────────────────────────────────
    // Notification (required for foreground service)
    // ─────────────────────────────────────────────────

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Screen Capture",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Apprentice AI screen recording"
                setShowBadge(false)
            }
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        return builder
            .setContentTitle("Apprentice AI")
            .setContentText("Recording screen for learning…")
            .setSmallIcon(android.R.drawable.ic_menu_camera)
            .setOngoing(true)
            .build()
    }
}
