package com.example.piliplus

/** Counts only time in which the startup window can receive user input. */
internal class StartupWatchdog(
    private val timeoutMillis: Long = 30_000,
    elapsedMillis: Long = 0,
) {
    private var elapsed = elapsedMillis.coerceIn(0, timeoutMillis)
    private var activeSince: Long? = null
    private var dartReady = false
    private var flutterDisplayed = false
    var complete = false
        private set

    fun setActive(active: Boolean, now: Long) {
        val since = activeSince
        if (since != null) elapsed += (now - since).coerceAtLeast(0)
        activeSince = if (active && !complete) now else null
    }

    fun ready() {
        dartReady = true
        updateCompletion()
    }

    fun displayed(displayed: Boolean) {
        flutterDisplayed = displayed
        updateCompletion()
    }

    private fun updateCompletion() {
        if (dartReady && flutterDisplayed) {
            complete = true
            activeSince = null
        }
    }

    fun elapsedMillis(now: Long): Long = (
        elapsed + (activeSince?.let { (now - it).coerceAtLeast(0) } ?: 0)
    ).coerceAtMost(timeoutMillis)

    fun remainingMillis(now: Long): Long = timeoutMillis - elapsedMillis(now)

    fun continueWaiting() {
        elapsed = 0
        activeSince = null
    }
}
