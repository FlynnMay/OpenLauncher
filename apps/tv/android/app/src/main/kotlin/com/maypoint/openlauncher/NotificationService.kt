package com.maypoint.openlauncher

import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class NotificationService : NotificationListenerService() {
    override fun onListenerConnected() {
        onConnected?.invoke()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        onPosted?.invoke(sbn)
    }

    companion object {
        var onConnected: (() -> Unit)? = null
        var onPosted: ((StatusBarNotification) -> Unit)? = null

        fun component(context: Context) =
            ComponentName(context, NotificationService::class.java)

        fun isEnabled(context: Context): Boolean {
            val enabled = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners",
            ) ?: return false
            return enabled.split(':').any {
                ComponentName.unflattenFromString(it) == component(context)
            }
        }
    }
}
