package ir.taranomhamdeli.taranom_hamdeli

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings

class StudyReminder : BroadcastReceiver() {
    companion object {
        private fun prefs(c: Context) = c.getSharedPreferences("apex_study_reminders", Context.MODE_PRIVATE)
        private fun boot(c: Context) = if (Build.VERSION.SDK_INT >= 24)
            Settings.Global.getInt(c.contentResolver, Settings.Global.BOOT_COUNT, -1) else -1
        fun next(c: Context, scope: String): Long {
            val p = prefs(c)
            return if (p.getInt("boot:$scope", -2) == boot(c)) p.getLong(scope, 0) else 0
        }
        fun restore(c: Context, now: Long) {
            val store = prefs(c)
            for ((scope, value) in store.all) {
                if (value !is Long || !store.contains("boot:$scope")) continue
                if (value <= now) {
                    store.edit().remove(scope).remove("boot:$scope").apply()
                } else if (value <= now + 86400000L) {
                    // Reuse the same PendingIntent so an upgrade cannot double the alarm.
                    try { update(c, scope, value) } catch (_: RuntimeException) {
                        // A revoked permission must not suppress the rest of the weekly plan.
                    }
                }
            }
        }
        fun update(c: Context, scope: String, at: Long?): String {
            val alarm = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val manager = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val intent = Intent(c, StudyReminder::class.java).setData(
                Uri.Builder().scheme("apex-study").authority("reminder").appendPath(scope).build())
            PlanAlarm.cancelRepeat(c,intent,44)
            if (at != null) {
                require(at > System.currentTimeMillis() && at <= System.currentTimeMillis() + 86400000L)
                val id = PlanAlarm.channel(c)
                if ((Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
                    || (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled())
                    || (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(id).importance == NotificationManager.IMPORTANCE_NONE)) return "denied"
            }
            intent.putExtra("at", at ?: 0)
            val pending = PendingIntent.getBroadcast(c, 1, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            if (at == null) {
                alarm.cancel(pending)
                manager.cancel(intent.dataString, 44)
                prefs(c).edit().remove(scope).remove("boot:$scope").apply()
                return "off"
            }
            try {
                if (Build.VERSION.SDK_INT < 31 || alarm.canScheduleExactAlarms()) {
                    PlanAlarm.exact(c,alarm,at,pending)
                } else alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            } catch (_: SecurityException) {
                alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            }
            prefs(c).edit().putLong(scope, at).putInt("boot:$scope", boot(c)).apply()
            return "scheduled"
        }
    }

    override fun onReceive(c: Context, intent: Intent) {
        val scope = intent.data?.lastPathSegment ?: return
        val at = intent.getLongExtra("at", -1)
        if (at != next(c, scope)) return
        prefs(c).edit().remove(scope).remove("boot:$scope").apply()
        if (!PlanAlarm.enabled(c) || !PlanAlarm.allowed(c) || System.currentTimeMillis() - at >= 600000L) return
        val open = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, PlanAlarm.channel(c))
            else Notification.Builder(c).setSound(PlanAlarm.uri(c))
        val note = PlanAlarm.timedNote(c,builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm).setContentTitle("یادآوری مطالعه")
            .setContentText("برای قدم بعدی، برنامه‌ات را ببین.").setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true).setContentIntent(open),intent,44)
        c.getSystemService(NotificationManager::class.java).notify(intent.dataString, 44, note)
    }
}
