package com.example.piliplus

import android.app.Activity
import android.app.ActivityManager
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.util.AtomicFile
import android.util.Log
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONObject
import java.io.File
import java.util.UUID

/** A drawable native recovery surface, independent of the failed Flutter view. */
class StartupRecoveryActivity : Activity() {
    private val handler = Handler(Looper.getMainLooper())
    private var launched = false
    private var activityResumed = false
    private var ready = false
    private var launchAttempted = false
    private var retirementStarted = false
    private var failedProcessExited = false
    private var safeRequested = false
    private var closing = false
    private var timeoutPrompt = false
    private var requestId = UUID.randomUUID().toString()
    private lateinit var title: TextView
    private lateinit var message: TextView
    private lateinit var retry: Button
    private lateinit var wait: Button
    private lateinit var close: Button

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        timeoutPrompt = intent.getBooleanExtra(TIMEOUT_PROMPT, false)
        launchAttempted = savedInstanceState?.getBoolean("launchAttempted") == true
        retirementStarted = savedInstanceState?.getBoolean("retirementStarted") == true
        failedProcessExited = savedInstanceState?.getBoolean("failedProcessExited") == true
        safeRequested = savedInstanceState?.getBoolean("safeRequested") == true
        closing = savedInstanceState?.getBoolean("closing") == true
        requestId = savedInstanceState?.getString("requestId") ?: requestId
        createContent()
    }

    private fun createContent() {
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            val padding = (24 * resources.displayMetrics.density).toInt()
            setPadding(padding, padding, padding, padding)
        }
        title = TextView(this).apply {
            id = R.id.startup_recovery_title
            setText(if (timeoutPrompt) R.string.startup_timeout_title else R.string.startup_recovery_title)
            gravity = Gravity.CENTER
            textSize = 22f
        }
        message = TextView(this).apply {
            id = R.id.startup_recovery_message
            setText(if (timeoutPrompt) R.string.startup_timeout_message else R.string.startup_recovery_message)
            gravity = Gravity.CENTER
            textSize = 16f
            setPadding(0, 24, 0, 24)
        }
        retry = Button(this).apply {
            id = R.id.startup_recovery_retry
            setText(if (timeoutPrompt) R.string.startup_retry_safely else R.string.startup_open_again)
            setOnClickListener {
                if (!activityResumed) return@setOnClickListener
                if (timeoutPrompt) safeRequested = true
                closing = false
                if (failedProcessExited) finishRecovery() else retireFailedProcess()
            }
        }
        wait = Button(this).apply {
            id = R.id.startup_recovery_wait
            setText(R.string.startup_keep_waiting)
            visibility = if (timeoutPrompt && !retirementStarted) View.VISIBLE else View.GONE
            setOnClickListener { returnToApp() }
        }
        close = Button(this).apply {
            id = R.id.startup_recovery_close
            setText(R.string.startup_close)
            setOnClickListener {
                if (!activityResumed) return@setOnClickListener
                closing = true
                if (failedProcessExited) finishAndRemoveTask() else retireFailedProcess()
            }
        }
        layout.addView(title)
        layout.addView(message)
        layout.addView(retry)
        layout.addView(wait)
        layout.addView(close)
        setContentView(ScrollView(this).apply {
            isFillViewport = true
            addView(layout)
        })
    }

    private fun failedProcess(): ActivityManager.RunningAppProcessInfo? {
        val expectedPid = intent.getIntExtra(FAILED_PROCESS, -1)
        return (getSystemService(ACTIVITY_SERVICE) as ActivityManager)
            .runningAppProcesses?.firstOrNull {
                it.uid == Process.myUid() && it.pid == expectedPid &&
                    it.pid != Process.myPid() &&
                    it.processName == applicationInfo.processName
            }
    }

    private fun retireFailedProcess() {
        if (!activityResumed || launched) return
        retry.isEnabled = false
        close.isEnabled = false
        wait.visibility = View.GONE
        val target = failedProcess()
        // The PID comes from our private caller and is also checked against our
        // UID/default process. A stale recovery activity cannot kill a new PID.
        if (target == null) {
            failedProcessExited = true
            finishRecovery()
            return
        }
        if (!retirementStarted) {
            retirementStarted = true
            Log.i(TAG, "retire pid=${target.pid} safe=$safeRequested")
            Process.killProcess(target.pid)
        }
        val deadline = SystemClock.uptimeMillis() + 3000
        fun waitForExit() {
            if (isFinishing || isDestroyed) return
            if (failedProcess() == null) {
                failedProcessExited = true
                finishRecovery()
            } else if (SystemClock.uptimeMillis() < deadline) {
                handler.postDelayed({ waitForExit() }, 100)
            } else {
                message.setText(R.string.startup_restart_failed)
                retry.isEnabled = true
                close.isEnabled = true
            }
        }
        handler.post { waitForExit() }
    }

    private fun finishRecovery() {
        ready = true
        retry.isEnabled = true
        close.isEnabled = true
        if (!activityResumed || launched) return
        if (closing) {
            finishAndRemoveTask()
            return
        }
        val replacement = (getSystemService(ACTIVITY_SERVICE) as ActivityManager)
            .runningAppProcesses?.firstOrNull {
                it.uid == Process.myUid() && it.pid != Process.myPid() &&
                    it.processName == applicationInfo.processName
            }
        if (replacement != null && replacement.pid != intent.getIntExtra(FAILED_PROCESS, -1)) {
            // Another recovery already replaced the failed process. Rejoin it
            // without clearing its task or leaving an unused recovery request.
            openMain(clearTask = false)
            return
        }
        if (safeRequested) {
            try {
                writeRecoveryRequest()
            } catch (error: Exception) {
                Log.w(TAG, "Could not persist manual recovery request", error)
                message.setText(R.string.startup_save_failed)
                return
            }
        }
        openMain(clearTask = true)
    }

    private fun writeRecoveryRequest() {
        // The default process has exited. Its next startup consumes this ID in
        // the journal transaction before deleting the request. Rewriting an ID
        // after an interrupted launch is safe and does not create a new retry.
        val record = JSONObject().put("version", 1).put("requestId", requestId)
        val file = AtomicFile(File(filesDir, "startup_recovery_request.json"))
        val stream = file.startWrite()
        try {
            stream.write(record.toString().toByteArray(Charsets.UTF_8))
            file.finishWrite(stream)
        } catch (error: Exception) {
            file.failWrite(stream)
            throw error
        }
    }

    private fun returnToApp() {
        if (!activityResumed || retirementStarted) return
        openMain(clearTask = false)
    }

    private fun openMain(clearTask: Boolean) {
        if (!activityResumed || launched || isFinishing || (clearTask && !ready)) return
        try {
            launchAttempted = true
            startActivity(Intent(this, MainActivity::class.java).apply {
                action = Intent.ACTION_MAIN
                addCategory(Intent.CATEGORY_LAUNCHER)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or if (clearTask)
                    Intent.FLAG_ACTIVITY_CLEAR_TASK else Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            })
            launched = true
            finish()
        } catch (error: RuntimeException) {
            Log.w(TAG, "Could not reopen app", error)
            message.setText(R.string.startup_restart_failed)
            retry.isEnabled = true
        }
    }

    override fun onResume() {
        super.onResume()
        activityResumed = true
        // A timeout first offers a choice. The normal Dart recovery path has
        // already committed and flushed its recovery intent before opening us.
        if ((!timeoutPrompt || retirementStarted || safeRequested || closing) && !launchAttempted) {
            if (failedProcessExited) finishRecovery() else retireFailedProcess()
        }
    }

    override fun onPause() {
        activityResumed = false
        super.onPause()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean("launchAttempted", launchAttempted)
        outState.putBoolean("retirementStarted", retirementStarted)
        outState.putBoolean("failedProcessExited", failedProcessExited)
        outState.putBoolean("safeRequested", safeRequested)
        outState.putBoolean("closing", closing)
        outState.putString("requestId", requestId)
        super.onSaveInstanceState(outState)
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    @Deprecated("Used for the native recovery screen on supported Android versions")
    override fun onBackPressed() {
        if (timeoutPrompt && !retirementStarted) returnToApp() else finishAndRemoveTask()
    }

    companion object {
        const val FAILED_PROCESS = "failedProcess"
        const val TIMEOUT_PROMPT = "timeoutPrompt"
        private const val TAG = "StartupWatchdog"
    }
}
