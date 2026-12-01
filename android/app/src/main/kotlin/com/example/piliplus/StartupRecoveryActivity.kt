package com.example.piliplus

import android.app.Activity
import android.app.ActivityManager
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

/**
 * A foreground, private trampoline in its own process. A cached AudioService
 * FlutterEngine cannot be reset by reopening MainActivity in the failed process.
 * All recovery intent/config writes are flushed before this activity is opened.
 */
class StartupRecoveryActivity : Activity() {
    private val handler = Handler(Looper.getMainLooper())
    private var launched = false
    private var foreground = false
    private var ready = false
    private var launchAttempted = false
    private lateinit var retry: Button

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val chinese = resources.configuration.locales[0].language == "zh"
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(48, 48, 48, 48)
        }
        val title = TextView(this).apply {
            text = if (chinese) "正在安全启动…" else "Starting safely…"
            gravity = Gravity.CENTER
            textSize = 20f
        }
        layout.addView(title)
        retry = Button(this).apply {
            text = if (chinese) "重新打开应用" else "Open app again"
            isEnabled = false
            setOnClickListener { openMain() }
        }
        layout.addView(retry)
        setContentView(layout)

        val manager = getSystemService(ACTIVITY_SERVICE) as ActivityManager
        // The private caller supplies its own PID. Verify that it is still our
        // default process, so a stale Activity cannot kill its replacement.
        val expectedPid = intent.getIntExtra("failedProcess", -1)
        launchAttempted = savedInstanceState?.getBoolean("launchAttempted") == true
        val target = manager.runningAppProcesses?.firstOrNull {
            it.uid == Process.myUid() && it.pid == expectedPid &&
                it.pid != Process.myPid() &&
                it.processName == applicationInfo.processName
        }
        if (target == null || launchAttempted) {
            ready = true
            retry.isEnabled = true
            return
        }
        Process.killProcess(target.pid)
        val deadline = SystemClock.uptimeMillis() + 3000
        fun waitForExit() {
            val stillRunning = manager.runningAppProcesses?.any {
                it.uid == Process.myUid() && it.pid == target.pid
            } == true
            if (!stillRunning) {
                ready = true
                retry.isEnabled = true
                openMain()
            } else if (SystemClock.uptimeMillis() < deadline) {
                handler.postDelayed({ waitForExit() }, 100)
            } else {
                title.text = if (chinese) "请重新打开应用以继续安全启动。"
                    else "Open the app again to continue safe startup."
            }
        }
        handler.post { waitForExit() }
    }

    private fun openMain() {
        if (!ready || !foreground || launched || isFinishing) return
        try {
            launchAttempted = true
            startActivity(Intent(this, MainActivity::class.java).apply {
                action = Intent.ACTION_MAIN
                addCategory(Intent.CATEGORY_LAUNCHER)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            })
            launched = true
            finish()
        } catch (_: RuntimeException) {
            // The foreground button remains available if the OS rejects launch.
        }
    }

    override fun onResume() {
        super.onResume()
        foreground = true
        if (!launchAttempted) openMain()
    }

    override fun onPause() {
        foreground = false
        super.onPause()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean("launchAttempted", launchAttempted)
        super.onSaveInstanceState(outState)
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }
}
