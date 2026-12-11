package ir.taranomhamdeli.taranom_hamdeli

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.media.AudioAttributes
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
        private fun channel(c: Context, voice: Boolean): String {
            val id = if (voice) "apex_study_voice" else "apex_study"
            if (Build.VERSION.SDK_INT >= 26) {
                val ch = NotificationChannel(id, if (voice) "یادآوری با گفتار فارسی" else "یادآوری مطالعه", NotificationManager.IMPORTANCE_DEFAULT)
                if (voice) ch.setSound(sound(c), AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build())
                c.getSystemService(NotificationManager::class.java).createNotificationChannel(ch)
            }
            return id
        }
        private fun sound(c: Context) = Uri.parse("android.resource://${c.packageName}/raw/apex_study_voice")

        fun update(c: Context, scope: String, at: Long?, voice: Boolean): String {
            val alarm = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val manager = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val intent = Intent(c, StudyReminder::class.java).setData(
                Uri.Builder().scheme("apex-study").authority("reminder").appendPath(scope).build())
            if (at != null) {
                require(at > System.currentTimeMillis() && at <= System.currentTimeMillis() + 86400000L)
                val id = channel(c, voice)
                if ((Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
                    || (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled())
                    || (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(id).importance == NotificationManager.IMPORTANCE_NONE)) return "denied"
            }
            intent.putExtra("at", at ?: 0).putExtra("voice", voice)
            val pending = PendingIntent.getBroadcast(c, 1, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            if (at == null) {
                alarm.cancel(pending)
                manager.cancel(intent.dataString, 44)
                prefs(c).edit().remove(scope).remove("boot:$scope").apply()
                return "off"
            }
            try {
                if (Build.VERSION.SDK_INT < 31 || alarm.canScheduleExactAlarms()) {
                    alarm.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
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
        val voice = intent.getBooleanExtra("voice", false)
        val open = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, channel(c, voice))
            else Notification.Builder(c).apply { if (voice) setSound(sound(c)) else setDefaults(Notification.DEFAULT_SOUND) }
        val note = builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm).setContentTitle("یادآوری مطالعه")
            .setContentText("برای قدم بعدی، برنامه‌ات را ببین.").setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true).setContentIntent(open).build()
        c.getSystemService(NotificationManager::class.java).notify(intent.dataString, 44, note)
    }
}
