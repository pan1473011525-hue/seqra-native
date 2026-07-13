package com.seqra.mobile.notification

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class DeadlineReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_REMIND) return
        val taskId = intent.getStringExtra(EXTRA_TASK_ID).orEmpty()
        val title = intent.getStringExtra(EXTRA_TASK_TITLE).orEmpty()
        SeqraNotificationManager(context).showDeadlineReminder(taskId, title)
    }

    companion object {
        const val ACTION_REMIND = "com.seqra.mobile.notification.DEADLINE_REMIND"
        const val EXTRA_TASK_ID = "task_id"
        const val EXTRA_TASK_TITLE = "task_title"
    }
}
