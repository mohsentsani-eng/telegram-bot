package ir.taranomhamdeli.taranom_hamdeli

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class FocusReminder : BroadcastReceiver() {
    companion object {
        const val CHANNEL = "apex_focus_end"
        fun channel(context: Context) {
            if (Build.VERSION.SDK_INT >= 26) {
                context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                    NotificationChannel(CHANNEL, "پایان مطالعه", NotificationManager.IMPORTANCE_HIGH))
            }
        }
        fun enabled(context: Context): Boolean {
            val manager = context.getSystemService(NotificationManager::class.java)
            return (Build.VERSION.SDK_INT < 24 || manager.areNotificationsEnabled()) &&
                (Build.VERSION.SDK_INT < 26 || manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE)
        }
    }
    override fun onReceive(context: Context, intent: Intent) {
        channel(context)
        if (!enabled(context)) return
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL)
            else Notification.Builder(context).setDefaults(Notification.DEFAULT_ALL)
        val note = builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("زمان مطالعه تمام شد")
            .setContentText("زمان‌سنج را باز کن تا زمان مطالعه را به گزارش منتقل کنی.")
            .setAutoCancel(true).setContentIntent(open).build()
        context.getSystemService(NotificationManager::class.java).notify(intent.dataString, 42, note)
    }
}
