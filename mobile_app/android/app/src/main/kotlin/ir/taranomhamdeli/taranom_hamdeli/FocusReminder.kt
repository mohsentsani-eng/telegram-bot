package ir.taranomhamdeli.taranom_hamdeli

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class FocusReminder : BroadcastReceiver() {
    companion object {
        fun channel(context: Context) = PlanAlarm.channel(context, focus = true)

        fun enabled(context: Context): Boolean {
            val manager = context.getSystemService(NotificationManager::class.java)
            if (!manager.areNotificationsEnabled()) return false
            if (Build.VERSION.SDK_INT < 26) return true
            val previous = manager.getNotificationChannel("apex_focus_end")
            return previous?.importance != NotificationManager.IMPORTANCE_NONE &&
                manager.getNotificationChannel(channel(context)).importance != NotificationManager.IMPORTANCE_NONE
        }
    }
    override fun onReceive(context: Context, intent: Intent) {
        if (!enabled(context)) return
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channel(context))
            else Notification.Builder(context).setSound(PlanAlarm.uri(context))
        val note = PlanAlarm.timedNote(context,builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("زمان مطالعه تمام شد")
            .setContentText("زمان‌سنج را باز کن تا زمان مطالعه را به گزارش منتقل کنی.")
            .setAutoCancel(true).setContentIntent(open),intent,42)
        context.getSystemService(NotificationManager::class.java).notify(intent.dataString, 42, note)
    }
}
