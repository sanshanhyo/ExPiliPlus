package com.example.piliplus

import android.content.Intent
import android.content.res.Configuration
import android.app.KeyguardManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import android.view.WindowManager.LayoutParams
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.ryanheise.audioservice.AudioServiceActivity
import java.util.UUID

class MainActivity : AudioServiceActivity() {
    private var exportUpdate: MethodChannel? = null
    private var pendingUpdate: Pair<java.io.File, MethodChannel.Result>? = null
    private var composeClipboard: MethodChannel? = null
    private var networkChannel: MethodChannel? = null
    private var startupChannel: MethodChannel? = null
    private var resumed = false
    private var restarting = false
    // Android can defer the first view draw until Flutter renders. Count the
    // initial resumed interval even before the first focus notification.
    private var windowFocused = true
    private var timeoutPromptShown = false
    private var startupCompleted = false
    private var readyKind: String? = null
    private val startupToken = UUID.randomUUID().toString()
    private val startupHandler = Handler(Looper.getMainLooper())
    private var startupWatchdog = StartupWatchdog()
    private val checkStartup = Runnable { updateStartupWatchdog() }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        exportUpdate = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yuri/release")
        exportUpdate?.setMethodCallHandler { call, result ->
            if (call.method != "save") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (pendingUpdate != null) {
                result.error("busy", "Update export pending", null)
                return@setMethodCallHandler
            }
            try {
                val name = requireNotNull(call.argument<String>("name"))
                val source = java.io.File(requireNotNull(call.argument<String>("path"))).canonicalFile
                val dir = requireNotNull(source.parentFile)
                require(name == source.name && name.endsWith(".apk") && source.isFile &&
                    dir.name.startsWith("yuri-update-") && dir.parentFile == cacheDir.canonicalFile)
                pendingUpdate = source to result
                startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/vnd.android.package-archive"
                    putExtra(Intent.EXTRA_TITLE, name)
                }, SAVE_UPDATE)
            } catch (_: Exception) {
                pendingUpdate = null
                result.error("export_failed", "Cannot open document picker", null)
            }
        }
        composeClipboard = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.sanshanhyo.expiliplus/compose_clipboard",
        )
        composeClipboard?.setMethodCallHandler { call, result ->
            if (call.method != "pasteImage") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val clip = try {
                (getSystemService(CLIPBOARD_SERVICE) as android.content.ClipboardManager).primaryClip
            } catch (_: SecurityException) {
                null
            }
            val uri = clip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
            if (uri == null || uri.scheme != "content") {
                result.success(null)
                return@setMethodCallHandler
            }
            kotlin.concurrent.thread {
                var temp: java.io.File? = null
                val path = try {
                    val mime = contentResolver.getType(uri)
                    require(mime?.startsWith("image/") == true)
                    val ext = android.webkit.MimeTypeMap.getSingleton()
                        .getExtensionFromMimeType(mime) ?: "img"
                    val file = java.io.File.createTempFile("compose-", ".$ext", cacheDir)
                    temp = file
                    requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                        file.outputStream().use { output ->
                            val bytes = ByteArray(32 * 1024)
                            var size = 0
                            while (true) {
                                val count = input.read(bytes)
                                if (count < 0) break
                                size += count
                                require(size <= 32 * 1024 * 1024)
                                output.write(bytes, 0, count)
                            }
                        }
                    }
                    val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    android.graphics.BitmapFactory.decodeFile(file.path, bounds)
                    require(bounds.outWidth > 0 && bounds.outHeight > 0)
                    require(bounds.outWidth.toLong() * bounds.outHeight <= 32_000_000L)
                    file.path
                } catch (_: Exception) {
                    temp?.delete()
                    null
                }
                runOnUiThread { result.success(path) }
            }
        }
        startupChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.sanshanhyo.expiliplus/startup_recovery",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "begin" -> result.success(mapOf("token" to startupToken))
                    "ready" -> {
                        val kind = call.argument<String>("kind")
                        if (call.argument<String>("token") != startupToken ||
                            (kind != "healthy" && kind != "recovery")) {
                            result.error("stale_startup", "Startup activity changed", null)
                        } else {
                            readyKind = kind
                            startupWatchdog.ready()
                            Log.i(STARTUP_TAG, "ready token=$startupToken kind=$kind")
                            updateStartupWatchdog()
                            result.success(null)
                        }
                    }
                    "restart" -> {
                        if (!resumed) {
                            result.error("not_foreground", "Recovery requires a foreground activity", null)
                        } else if (restarting) {
                            result.success(null)
                        } else if (openRecovery(prompt = false)) {
                            restarting = true
                            result.success(null)
                        } else {
                            result.error("restart_failed", "Could not open startup recovery", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
        requestStartupStatus()
        networkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "io.github.sanshanhyo.expiliplus/network_type",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCellularNetworkType" -> result.success(AndroidHelper.cellularNetworkType())
                    "startCellularNetworkListener" -> {
                        AndroidHelper.startCellularNetworkListener()
                        result.success(null)
                    }
                    "stopCellularNetworkListener" -> {
                        AndroidHelper.stopCellularNetworkListener()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun requestStartupStatus() {
        if (isDestroyed) return
        try {
            startupChannel?.invokeMethod("requestStartupStatus", mapOf("token" to startupToken))
        } catch (error: RuntimeException) {
            Log.w(STARTUP_TAG, "Could not query current startup status", error)
        }
    }

    private fun openRecovery(prompt: Boolean): Boolean {
        return try {
            startActivity(Intent(this, StartupRecoveryActivity::class.java).apply {
                putExtra(StartupRecoveryActivity.FAILED_PROCESS, android.os.Process.myPid())
                putExtra(StartupRecoveryActivity.TIMEOUT_PROMPT, prompt)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            })
            true
        } catch (error: RuntimeException) {
            Log.w(STARTUP_TAG, "Could not open native startup recovery", error)
            false
        }
    }

    private fun updateStartupWatchdog() {
        startupHandler.removeCallbacks(checkStartup)
        if (isFinishing || isDestroyed) return
        if (startupWatchdog.complete) {
            if (!startupCompleted) {
                startupCompleted = true
                Log.i(STARTUP_TAG, "complete token=$startupToken kind=$readyKind")
            }
            return
        }
        val now = SystemClock.uptimeMillis()
        val unlocked = !(getSystemService(KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked
        val interactive = (getSystemService(POWER_SERVICE) as PowerManager).isInteractive
        val active = resumed && windowFocused && unlocked && interactive && !timeoutPromptShown
        startupWatchdog.setActive(active, now)
        if (active && startupWatchdog.remainingMillis(now) == 0L) {
            Log.w(STARTUP_TAG, "timeout token=$startupToken foregroundMs=${startupWatchdog.elapsedMillis(now)}")
            if (openRecovery(prompt = true)) {
                timeoutPromptShown = true
                startupWatchdog.setActive(false, now)
                return
            }
        }
        if (resumed) {
            val delay = startupWatchdog.remainingMillis(now).coerceIn(250, 1000)
            startupHandler.postDelayed(checkStartup, delay)
        }
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        startupWatchdog.displayed(true)
        requestStartupStatus()
        updateStartupWatchdog()
    }

    override fun onFlutterUiNoLongerDisplayed() {
        startupWatchdog.displayed(false)
        super.onFlutterUiNoLongerDisplayed()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        windowFocused = hasFocus
        updateStartupWatchdog()
    }
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (AndroidHelper.isFoldable) {
            AndroidHelper.ToDart.onConfigurationChanged?.run()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        startupWatchdog = StartupWatchdog(
            elapsedMillis = savedInstanceState?.getLong("startupElapsed") ?: 0,
        )
        timeoutPromptShown = savedInstanceState?.getBoolean("startupPromptShown") == true
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes.layoutInDisplayCutoutMode =
                LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    // The APK has already passed the release hash check. Stream it to a
    // user-chosen document without installing or requesting storage access.
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE_UPDATE) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val (source, result) = pendingUpdate ?: return
        pendingUpdate = null
        val destination = data?.data
        if (resultCode != RESULT_OK || destination == null) {
            result.success(false)
            return
        }
        kotlin.concurrent.thread {
            try {
                require(destination.scheme == "content")
                requireNotNull(contentResolver.openOutputStream(destination, "wt")).use { sink ->
                    source.inputStream().use { it.copyTo(sink) }
                }
                runOnUiThread { result.success(true) }
            } catch (_: Exception) {
                runOnUiThread { result.error("export_failed", "Unable to save update", null) }
            }
        }
    }

    override fun onDestroy() {
        exportUpdate?.setMethodCallHandler(null)
        exportUpdate = null
        pendingUpdate?.second?.success(false)
        pendingUpdate = null
        startupHandler.removeCallbacks(checkStartup)
        AndroidHelper.stopCellularNetworkListener()
        composeClipboard?.setMethodCallHandler(null)
        composeClipboard = null
        networkChannel?.setMethodCallHandler(null)
        networkChannel = null
        startupChannel?.setMethodCallHandler(null)
        startupChannel = null
        stopService(Intent(this, com.ryanheise.audioservice.AudioService::class.java))
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        if (timeoutPromptShown) {
            // Returning from the prompt is an explicit request to wait again.
            timeoutPromptShown = false
            startupWatchdog.continueWaiting()
        }
        requestStartupStatus()
        updateStartupWatchdog()
    }

    override fun onPause() {
        resumed = false
        updateStartupWatchdog()
        super.onPause()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putLong("startupElapsed", startupWatchdog.elapsedMillis(SystemClock.uptimeMillis()))
        outState.putBoolean("startupPromptShown", timeoutPromptShown)
        super.onSaveInstanceState(outState)
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        AndroidHelper.ToDart.onUserLeaveHint?.run()
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration?) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        AndroidHelper.isPipMode = isInPictureInPictureMode
    }

    companion object {
        private const val SAVE_UPDATE = 0x79A1
        private const val STARTUP_TAG = "StartupWatchdog"
    }
}
