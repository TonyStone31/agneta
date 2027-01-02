package us.tonystone.agneta

import android.app.AlertDialog
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings

/**
 * Whether Android lets a computer's request to unlock come up by itself. It
 * takes the permission for full screen notifications away from apps that are no
 * phone or alarm clock, and only the person can give it back.
 */
object AskAlerts {
    enum class Missing(val title: String, val row: String, val text: String) {
        Notices("Allow unlock requests", "Off. This phone does not show when a computer asks. Tap to allow the notifications",
            "Android does not let Agneta show its notifications for unlock requests, so you do not see when a computer asks this phone to unlock it. Allow the notifications, \"Unlock requests\" too."),
        FullScreen("Show unlock requests by themselves", "Off. You have to open the notification first. Tap to allow full screen notifications",
            "When a computer asks this phone to unlock it, Android only puts a notification in the list. Allow full screen notifications for Agneta, and the unlock screen comes up by itself while the phone is locked. While you use the phone, it is a banner to tap."),
    }

    fun missing(context: Context): Missing? {
        val notifications = context.getSystemService(NotificationManager::class.java)
        val channel = notifications.getNotificationChannel(ListenService.LOUD)
        return when {
            // below high it makes no banner and opens nothing
            !notifications.areNotificationsEnabled() || channel != null && channel.importance < NotificationManager.IMPORTANCE_HIGH -> Missing.Notices
            Build.VERSION.SDK_INT >= 34 && !notifications.canUseFullScreenIntent() -> Missing.FullScreen
            else -> null
        }
    }

    fun openSettings(context: Context, missing: Missing) {
        val app = Uri.parse("package:${context.packageName}")
        val notices = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        val first = if (missing == Missing.FullScreen && Build.VERSION.SDK_INT >= 34) Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, app) else notices
        for (intent in listOf(first, notices, Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app)))
            if (runCatching { context.startActivity(intent) }.isSuccess) return
    }

    /** The question for it, once each time it went missing; the row in the settings stays. Null when there is nothing to ask. */
    fun question(context: Context, store: Store): AlertDialog.Builder? {
        if (store.computers.none { !it.isPhone }) return null
        val missing = missing(context)
        if (Choices.alertAsked(context) == (missing?.name ?: "")) return null
        Choices.setAlertAsked(context, missing?.name ?: "")
        if (missing == null) return null
        return AlertDialog.Builder(context).setTitle("${missing.title}?").setMessage(missing.text)
            .setPositiveButton("Open the settings") { _, _ -> openSettings(context, missing) }
            .setNegativeButton("Not now", null)
    }
}
