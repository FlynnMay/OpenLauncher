package com.maypoint.openlauncher

import android.Manifest
import android.accessibilityservice.AccessibilityService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.SystemClock
import android.provider.Settings
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent
import kotlinx.coroutines.delay

class HomeButtonService : AccessibilityService() {
    private var stockHome: ComponentName? = null

    override fun onServiceConnected() {
        connected = true
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val info = packageManager
            .resolveActivity(home, PackageManager.MATCH_DEFAULT_ONLY)?.activityInfo
        stockHome = info
            ?.takeIf { it.packageName != packageName && it.packageName != "android" }
            ?.let { ComponentName(it.packageName, it.name) }

        if (SystemClock.elapsedRealtime() < BOOT_WINDOW_MS ||
            UpdateInstaller.justUpdated(this)
        ) {
            showLauncher()
        }
    }

    override fun onKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode != KeyEvent.KEYCODE_HOME) return false
        if (event.action == KeyEvent.ACTION_UP) showLauncher()
        return true
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        val stock = stockHome ?: return
        if (event?.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            event.packageName?.toString() == stock.packageName &&
            event.className?.toString() == stock.className
        ) {
            showLauncher()
        }
    }

    override fun onDestroy() {
        connected = false
        super.onDestroy()
    }

    private fun showLauncher() {
        startActivity(
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    override fun onInterrupt() = Unit

    companion object {
        private const val BOOT_WINDOW_MS = 3 * 60 * 1000L

        @Volatile
        var connected = false
            private set

        suspend fun reconnectIfStuck(context: Context): Boolean {
            if (connected || !isEnabled(context) || !canSwitch(context)) return false
            setEnabled(context, false)
            delay(RETRY_SETTLE_MS)
            setEnabled(context, true)
            return true
        }

        private const val RETRY_SETTLE_MS = 300L

        fun isEnabled(context: Context): Boolean {
            val me = ComponentName(context, HomeButtonService::class.java)
            val enabled = Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
            ).orEmpty()
            return enabled.split(':').any { ComponentName.unflattenFromString(it) == me }
        }

        fun canSwitch(context: Context) =
            context.checkSelfPermission(Manifest.permission.WRITE_SECURE_SETTINGS) ==
                PackageManager.PERMISSION_GRANTED

        fun setEnabled(context: Context, enabled: Boolean) {
            val resolver = context.contentResolver
            val me = ComponentName(context, HomeButtonService::class.java)
            val others = Settings.Secure
                .getString(resolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
                .orEmpty()
                .split(':')
                .filter { it.isNotBlank() && ComponentName.unflattenFromString(it) != me }
            val services = if (enabled) others + me.flattenToString() else others
            Settings.Secure.putString(
                resolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
                services.joinToString(":"),
            )
            if (enabled) {
                Settings.Secure.putInt(resolver, Settings.Secure.ACCESSIBILITY_ENABLED, 1)
            }
        }
    }
}
