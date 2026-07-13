package com.seqra.mobile.notification

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager as AndroidNotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/**
 * Notification infrastructure skeleton for Seqra Android.
 *
 * Phase 1: Permission structure and channel registration only.
 * Phase 2: Actual notification scheduling with WorkManager.
 */
class SeqraNotificationManager(private val context: Context) {

    companion object {
        const val CHANNEL_SYNC = "seqra_sync"
        const val CHANNEL_DEADLINE = "seqra_deadline"
        const val CHANNEL_GENERAL = "seqra_general"
    }

    private val manager: AndroidNotificationManager =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as AndroidNotificationManager

    /**
     * Returns whether the app holds POST_NOTIFICATIONS permission.
     * On API < 33, this is always true (granted at install time).
     */
    fun hasNotificationPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    /**
     * Creates notification channels. Idempotent — safe to call on every app start.
     */
    fun createChannels() {
        val syncChannel = NotificationChannel(
            CHANNEL_SYNC,
            "同步",
            AndroidNotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "任务同步状态通知"
        }
        manager.createNotificationChannel(syncChannel)

        val deadlineChannel = NotificationChannel(
            CHANNEL_DEADLINE,
            "截止日期",
            AndroidNotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = "任务截止日期提醒"
        }
        manager.createNotificationChannel(deadlineChannel)
    }

    /**
     * Placeholder: Show a simple sync result notification.
     * Phase 2: Replace with structured, actionable notifications.
     */
    fun showSyncResult(title: String, body: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        val notification = NotificationCompat.Builder(context, CHANNEL_SYNC)
            .setSmallIcon(android.R.drawable.ic_popup_sync)
            .setContentTitle(title)
            .setContentText(body)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setAutoCancel(true)
            .build()
        manager.notify(1, notification)
    }

    fun showDeadlineReminder(taskId: String, taskTitle: String) {
        if (!hasNotificationPermission()) return
        val notification = NotificationCompat.Builder(context, CHANNEL_DEADLINE)
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle("任务截止日期提醒")
            .setContentText("$taskTitle 今天截止")
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .build()
        manager.notify(deadlineNotificationId(taskId), notification)
    }

    fun cancelDeadlineReminder(taskId: String) {
        manager.cancel(deadlineNotificationId(taskId))
    }

    private fun deadlineNotificationId(taskId: String): Int = 10_000 + (taskId.hashCode() and 0x3fff_ffff)
}
