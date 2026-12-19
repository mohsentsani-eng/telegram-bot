package ir.taranomhamdeli.taranom_hamdeli

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import org.json.JSONObject
import java.util.Calendar

/** Only timing and opaque task identifiers enter the private alarm queue. */
class PlanAlarm : BroadcastReceiver() {
    companion object {
        private const val MIN = 60000L
        private val messages = mapOf("review" to "تکلیف‌های بدون ساعت امروز را مرور کن.", "before" to "کمی تا شروع نوبتت مانده. آماده‌ای؟", "start" to "وقت شروع نوبت مطالعه است.",
            "late" to "اگر هنوز شروع نکردی، می‌توانی از یک قدم کوچک شروع کنی.", "end" to "نوبت مطالعه تمام شد. اگر خواستی گزارشت را ثبت کن.")
        private fun prefs(c: Context) = c.getSharedPreferences("apex_plan_alarm", Context.MODE_PRIVATE)
        private fun events(c: Context) = JSONObject(prefs(c).getString("events", "{}") ?: "{}")
        fun enabled(c: Context) = prefs(c).getBoolean("enabled", true)
        fun sound(c: Context): String {
            val value = prefs(c).getString("sound", "calm") ?: "calm"
            return if (value == "persian") "calm" else value
        }
        fun ringing(c: Context) = prefs(c).getBoolean("alarm", false)
        fun attributes(c: Context) = AudioAttributes.Builder()
            .setUsage(if (ringing(c)) AudioAttributes.USAGE_ALARM else AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()

        fun exact(c: Context, alarm: AlarmManager, at: Long, pending: PendingIntent) {
            if (ringing(c)) {
                val show = PendingIntent.getActivity(c,46,Intent(c,MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE)
                alarm.setAlarmClock(AlarmManager.AlarmClockInfo(at,show),pending)
            } else alarm.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,pending)
        }
        fun decorate(c: Context, builder: Notification.Builder): Notification {
            if (Build.VERSION.SDK_INT < 26) builder.setSound(uri(c),attributes(c))
            if (ringing(c)) {
                builder.setCategory(Notification.CATEGORY_ALARM).setPriority(Notification.PRIORITY_HIGH)
                if (Build.VERSION.SDK_INT >= 26) builder.setTimeoutAfter(45000L)
            }
            return builder.build().apply {
                if (ringing(c) && Build.VERSION.SDK_INT >= 26 && uri(c) != null) {
                    flags = flags or Notification.FLAG_INSISTENT
                }
            }
        }

        // A snooze for a focus or one-off notification never changes study time.
        fun timedNote(c:Context, builder:Notification.Builder, original:Intent, id:Int):Notification {
            val key = original.dataString ?: return decorate(c,builder)
            fun action(name:String) = PendingIntent.getBroadcast(c,id,
                Intent(c,PlanAlarm::class.java).setAction(name).setData(Uri.parse(key))
                  .putExtra("id",id),PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            builder.addAction(android.R.drawable.ic_media_pause,"توقف",action("dismissTimer"))
            builder.addAction(android.R.drawable.ic_lock_idle_alarm,"۵ دقیقه دیگر",action("laterTimer"))
            return decorate(c,builder)
        }
        fun cancelRepeat(c:Context, original:Intent, id:Int) {
            val callback=Intent(c,PlanAlarm::class.java).setAction("repeatTimer").setData(original.data)
            val repeat=PendingIntent.getBroadcast(c,id,callback,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE)
            if (repeat!=null) c.getSystemService(AlarmManager::class.java).cancel(repeat)
        }
        fun uri(c: Context): Uri? = when (val value = sound(c)) {
            "calm" -> Uri.parse("android.resource://${c.packageName}/raw/apex_calm")
            "silent" -> null
            "default" -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            else -> Uri.parse(value)
        }
        fun before(c: Context) = prefs(c).getInt("before", 10)
        fun late(c: Context) = prefs(c).getInt("late", 5)
        fun reviewHour(c: Context) = prefs(c).getInt("reviewHour", 17)

        // Keep delivery and skip markers tied to the same study occurrence
        // when an offset changes. A snoozed notification keeps its identity.
        private fun retime(row: JSONObject, offset: Int, now: Long) {
            val delta = (offset - row.getInt("offset")) * MIN
            if (delta == 0L) return
            row.put("offset", offset)
            for (field in listOf("skip", "delivered")) {
                if (row.optLong(field) > 0) row.put(field, row.getLong(field) + delta)
            }
            advance(row, now)
        }

        fun setOptions(c: Context, enabled: Boolean, sound: String,
                       lead: Int = before(c), delay: Int = late(c), hour: Int = reviewHour(c), alarmMode:Boolean = ringing(c)) {
            require(lead in 1..60 && delay in 1..60 && hour in 0..23)
            val rows = events(c)
            val now = System.currentTimeMillis()
            if (lead != before(c) || delay != late(c) || hour != reviewHour(c)) {
                for (key in rows.keys().asSequence().toList()) {
                    val row = rows.getJSONObject(key)
                    when (row.getString("phase")) {
                        "before" -> retime(row, -lead, now)
                        "review" -> {
                            val slot = row.getJSONObject("slot")
                            if (hour*60 != slot.getInt("minute")) {
                                slot.put("minute",hour*60)
                                if (row.optLong("delivered") == 0L) advance(row, now)
                            }
                        }
                        "start" -> {
                            val id = key.removeSuffix("start") + "late"
                            val slot = row.getJSONObject("slot")
                            val existing = rows.optJSONObject(id)
                            if (delay >= slot.getInt("duration")) {
                                rows.remove(id)
                                c.getSystemService(NotificationManager::class.java).cancel(id,45)
                            } else if (existing != null) {
                                retime(existing, delay, now)
                            } else {
                                val fresh = JSONObject().put("slot",slot).put("phase","late")
                                    .put("signature",row.getString("signature")).put("offset",delay)
                                if (row.optLong("skip") > 0) fresh.put("skip",row.getLong("skip")+delay*MIN)
                                advance(fresh,now)
                                rows.put(id,fresh)
                            }
                        }
                    }
                }
            }
            prefs(c).edit().putBoolean("alarm",alarmMode).putBoolean("enabled", enabled).putString("sound", sound)
                .putInt("before",lead).putInt("late",delay).putInt("reviewHour",hour).apply()
            if (!enabled) for (key in rows.keys()) {
                rows.getJSONObject(key).remove("snooze")
                c.getSystemService(NotificationManager::class.java).cancel(key, 45)
            }
            if (enabled) refreshPast(rows, System.currentTimeMillis())
            save(c, rows)
        }
        fun allowed(c: Context): Boolean {
            val manager = c.getSystemService(NotificationManager::class.java)
            return manager.areNotificationsEnabled() && (Build.VERSION.SDK_INT < 26 ||
                manager.getNotificationChannel(channel(c)).importance != NotificationManager.IMPORTANCE_NONE)
        }
        fun channel(c: Context, focus: Boolean = false): String {
            val sound = uri(c)
            val prefix = if (focus) "apex_timer_" else "apex_plan_"
            val id = prefix + (if (ringing(c)) "alarm_" else "") + java.util.UUID.nameUUIDFromBytes(sound.toString().toByteArray())
            if (Build.VERSION.SDK_INT >= 26) {
                val name = (if (focus) "پایان مطالعه" else "یادآوری برنامه") + (if (ringing(c)) " · زنگ" else "")
                val priority = if (focus || ringing(c)) NotificationManager.IMPORTANCE_HIGH else NotificationManager.IMPORTANCE_DEFAULT
                val channel = NotificationChannel(id, name, priority)
                channel.setSound(sound, attributes(c))
                c.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
            }
            return id
        }
        private fun first(slot: JSONObject, offset: Int, now: Long): Long {
            val cal = Calendar.getInstance()
            cal.timeInMillis = now
            val minute = slot.getInt("minute")
            cal.set(Calendar.HOUR_OF_DAY, minute / 60)
            cal.set(Calendar.MINUTE, minute % 60)
            cal.set(Calendar.SECOND, 0)
            cal.set(Calendar.MILLISECOND, 0)
            if (slot.isNull("weekday")) {
                val date = slot.getString("date").split("-").map { it.toInt() }
                cal.set(date[0], date[1]-1, date[2])
            } else {
                val day = slot.getInt("weekday") % 7 + 1
                cal.add(Calendar.DATE, (day - cal.get(Calendar.DAY_OF_WEEK) + 7) % 7 - 7)
            }
            cal.add(Calendar.MINUTE, offset)
            if (!slot.isNull("weekday")) while (cal.timeInMillis <= now) cal.add(Calendar.DATE, 7)
            return if (cal.timeInMillis > now) cal.timeInMillis else 0
        }

        fun replace(c: Context, scope: String, source: String, slots: List<Map<String, Any?>>) {
            val rows = events(c)
            val prefix = "$scope/$source/"
            val reviewPrefix = "$scope/review/"
            val stale = rows.keys().asSequence().filter {
                it.startsWith(prefix) || (it.startsWith(reviewPrefix) && rows.getJSONObject(it).optBoolean(source))
            }.toMutableSet()
            val now = System.currentTimeMillis()
            var changed = false
            for (fields in slots) {
                val slot = JSONObject(fields)
                // Both sources share a single check-in. Completing one must not
                // cancel the other, or resurrect an already delivered reminder.
                if (slot.optBoolean("review")) {
                    slot.put("minute",reviewHour(c)*60)
                    val key = reviewPrefix + slot.getString("date")
                    stale.remove(key)
                    val review = rows.optJSONObject(key) ?: JSONObject()
                        .put("phase","review").put("slot",slot).put("offset",0)
                        .put("due",first(slot,0,now))
                    if (!review.optBoolean(source)) {
                        rows.put(key,review.put(source,true))
                        changed = true
                    }
                    continue
                }
                val duration = slot.getInt("duration")
                val offsets = mapOf("before" to -before(c), "start" to 0, "late" to late(c), "end" to duration)
                for ((phase, offset) in offsets) {
                    if (phase == "late" && duration <= offset) continue
                    val key = prefix + slot.getString("id") + "/" + phase
                    stale.remove(key)
                    val signature = listOf(slot.optString("date"),slot.optInt("weekday"),slot.getInt("minute"),duration).joinToString("|")
                    val current = rows.optJSONObject(key)
                    if (current != null && current.optString("signature") == signature) {
                        if (offset != current.getInt("offset")) {
                            retime(current, offset, now)
                            changed = true
                        }
                        continue
                    }
                    c.getSystemService(NotificationManager::class.java).cancel(key, 45)
                    changed = true
                    rows.put(key, JSONObject().put("signature",signature).put("phase",phase).put("offset",offset)
                        .put("slot",slot).put("due",first(slot,offset,now)))
                }
            }
            if (!changed && stale.isEmpty()) return
            for (key in stale) {
                if (key.startsWith(reviewPrefix)) {
                    val row = rows.getJSONObject(key)
                    row.remove(source)
                    if (row.optBoolean("personal") || row.optBoolean("advisor")) continue
                }
                rows.remove(key)
                c.getSystemService(NotificationManager::class.java).cancel(key, 45)
            }
            save(c, rows)
        }

        fun focusDeadline(c: Context, scope: String, at: Long?) {
            val edit = prefs(c).edit()
            if (at == null) edit.remove("focus:$scope") else edit.putLong("focus:$scope",at)
            edit.apply()
        }
        fun started(c: Context, scope: String, id: String, start: Long, focusScope: String, completed: Boolean) {
            val rows = events(c)
            for (source in listOf("personal","advisor")) {
                val end = rows.optJSONObject("$scope/$source/$id/end")
                if (end != null && end.optLong("due") == start + end.getInt("offset") * MIN) {
                    end.put("focusScope", focusScope)
                }
                val phases = if (completed) listOf("before","start","late","end") else listOf("before","start","late")
                for (phase in phases) {
                    val key = "$scope/$source/$id/$phase"
                    val row = rows.optJSONObject(key) ?: continue
                    val event = start + row.getInt("offset") * MIN
                    row.put("skip",event)
                    if (row.optLong("due") == event) advance(row, event)
                    if (row.optLong("delivered") == event) {
                        row.remove("snooze")
                        row.remove("delivered")
                        c.getSystemService(NotificationManager::class.java).cancel(key, 45)
                    }
                }
            }
            save(c, rows)
        }
        private fun advance(row: JSONObject, now: Long) {
            val slot = row.getJSONObject("slot")
            val offset = row.getInt("offset")
            val at = first(slot,offset,now)
            row.put("due", if (at > 0 && (row.optLong("skip") == at || row.optLong("delivered") == at)) first(slot,offset,at) else at)
        }
        private fun refreshPast(rows: JSONObject, now: Long) {
            for (key in rows.keys()) {
                val row = rows.getJSONObject(key)
                if (row.optLong("due") <= now) advance(row,now)
                if (row.optLong("snooze") <= now) row.remove("snooze")
            }
        }
        private fun save(c: Context, rows: JSONObject) {
            prefs(c).edit().putString("events",rows.toString()).apply()
            val alarm = c.getSystemService(AlarmManager::class.java)
            val pending = PendingIntent.getBroadcast(c, 45, Intent(c,PlanAlarm::class.java).setAction("tick"),PendingIntent.FLAG_IMMUTABLE)
            val next = rows.keys().asSequence().flatMap { key ->
                val row = rows.getJSONObject(key)
                sequenceOf(row.optLong("due"),row.optLong("snooze"))
            }.filter { it > 0 }.minOrNull()
            if (next == null || !enabled(c)) { alarm.cancel(pending); return }
            if (Build.VERSION.SDK_INT < 31 || alarm.canScheduleExactAlarms()) {
                try { exact(c,alarm,next,pending); return } catch (_: SecurityException) {}
            }
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,next,pending)
        }
        // Only a live, one-use handle from our own notification can open a timer.
        // The launcher activity is exported. Never trust a subject or account from an intent.
        const val START_STUDY = "apex360.startStudy"
        fun takeStart(c: Context, token: String, scope: String): Map<String,Any>? {
            if (token.length != 36 || !enabled(c)) return null
            val rows = events(c)
            for (key in rows.keys()) {
                if (!key.startsWith("$scope/personal/") && !key.startsWith("$scope/advisor/")) continue
                val row = rows.getJSONObject(key)
                if (row.optString("launch") != token) continue
                val start = row.optLong("delivered") - row.optInt("offset") * MIN
                val slot = row.getJSONObject("slot")
                val now = System.currentTimeMillis()
                if (now < row.optLong("delivered") || now >= start + slot.getInt("duration") * MIN) return null
                row.remove("launch")
                row.remove("snooze")
                save(c, rows)
                c.getSystemService(NotificationManager::class.java).cancel(key,45)
                return mapOf("id" to slot.getString("id"), "start" to start)
            }
            return null
        }
        private fun notify(c: Context, key: String, row: JSONObject, delivery: Long) {
            if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
            val open = PendingIntent.getActivity(c, 0, Intent(c,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE)
            val snooze = Intent(c,PlanAlarm::class.java).setAction("snooze").setData(Uri.Builder().scheme("apex-plan").authority("later")
                .appendPath(key).appendPath(delivery.toString()).build())
            val later = PendingIntent.getBroadcast(c,45,snooze,PendingIntent.FLAG_IMMUTABLE)
            val stop = PendingIntent.getBroadcast(c,45,Intent(snooze).setAction("stop"),PendingIntent.FLAG_IMMUTABLE)
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c,channel(c)) else Notification.Builder(c).setSound(uri(c))
            if (row.optString("phase") in listOf("before","start","late")) {
                val handle = java.util.UUID.randomUUID().toString()
                row.put("launch",handle)
                val intent = Intent(c,MainActivity::class.java).setAction(START_STUDY)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP).putExtra("handle",handle)
                val go = PendingIntent.getActivity(c,handle.hashCode(),intent,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT)
                builder.addAction(android.R.drawable.ic_media_play,"شروع مطالعه",go)
            }
            c.getSystemService(NotificationManager::class.java).notify(key,45,decorate(c,builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle("برنامهٔ مطالعه").setContentText(messages[row.getString("phase")])
                .setVisibility(Notification.VISIBILITY_PRIVATE).setContentIntent(open).setAutoCancel(true)
                .addAction(android.R.drawable.ic_media_pause,"توقف",stop)
                .addAction(android.R.drawable.ic_lock_idle_alarm,"۵ دقیقه دیگر",later)))
        }
    }

    override fun onReceive(c: Context, intent: Intent) {
        val rows = events(c)
        val now = System.currentTimeMillis()
        if (!enabled(c) && intent.getIntExtra("id",0)!=42) return
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            StudyReminder.restore(c, now)
        }
        when (intent.action) {
            "dismissTimer","laterTimer","repeatTimer" -> {
                val id=intent.getIntExtra("id",0)
                if(id!=42 && id!=44)return
                val callback=Intent(c,PlanAlarm::class.java).setData(intent.data)
                    .setAction("repeatTimer").putExtra("id",id)
                val manager=c.getSystemService(NotificationManager::class.java)
                manager.cancel(intent.dataString,id)
                cancelRepeat(c,intent,id)
                if(intent.action=="laterTimer"){
                    val alarm=c.getSystemService(AlarmManager::class.java)
                    val repeat=PendingIntent.getBroadcast(c,id,callback,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                    try {
                        if(Build.VERSION.SDK_INT>=31 && !alarm.canScheduleExactAlarms())throw SecurityException()
                        exact(c,alarm,now+5*MIN,repeat)
                    } catch(_:SecurityException){alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,now+5*MIN,repeat)}
                }else if(intent.action=="repeatTimer" && allowed(c)){
                    val open=PendingIntent.getActivity(c,0,Intent(c,MainActivity::class.java),PendingIntent.FLAG_IMMUTABLE)
                    val b=if(Build.VERSION.SDK_INT>=26)Notification.Builder(c,channel(c,id==42)) else Notification.Builder(c)
                    manager.notify(intent.dataString,id,timedNote(c,b.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                        .setContentTitle(if(id==42)"پایان مطالعه" else "یادآوری مطالعه")
                        .setContentIntent(open).setAutoCancel(true),intent,id))
                }
                return
            }
            "snooze","stop" -> {
                val paths = intent.data?.pathSegments ?: return
                val key = paths.firstOrNull() ?: return
                val row = rows.optJSONObject(key) ?: return
                if (row.optLong("delivered") != paths.last().toLongOrNull()) return
                row.remove("launch")
                // A scheduled follow-up within the snooze window takes its place.
                val until = now + 5 * MIN
                val prefix = key.substringBeforeLast('/') + "/"
                val nextPhase = messages.keys.mapNotNull { phase ->
                    rows.optJSONObject(prefix + phase)?.optLong("due")
                }.filter { it > now }.minOrNull()
                row.remove("snooze")
                if (intent.action=="snooze" && (nextPhase == null || nextPhase > until + 30000L)) {
                    row.put("snooze", until)
                }
                c.getSystemService(NotificationManager::class.java).cancel(key,45)
            }
            "tick" -> for (key in rows.keys()) {
                val row = rows.getJSONObject(key)
                val due = row.optLong("due")
                val later = row.optLong("snooze")
                if (due in 1..now) {
                    val focus = prefs(c).getLong("focus:" + row.optString("focusScope"),0)
                    val timerEndsHere = row.getString("phase") == "end" && kotlin.math.abs(focus - due) < MIN
                    val start = due - row.getInt("offset") * MIN
                    val end = start + row.getJSONObject("slot").getInt("duration") * MIN
                    val expires = when (row.getString("phase")) {
                        "review" -> start + 60 * MIN
                        "before" -> start
                        "start" -> minOf(start + late(c) * MIN, end)
                        "late" -> end
                        else -> end + 10 * MIN
                    }
                    if (now < expires && !timerEndsHere) {
                        row.put("delivered",due)
                        notify(c,key,row,due)
                    }
                    row.remove("focusScope")
                    advance(row,now)
                }
                if (later in 1..now) {
                    row.remove("snooze")
                    if (now - later < 10 * MIN && due !in 1..now) notify(c,key,row,row.optLong("delivered"))
                }
            }
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED -> {
                for (key in rows.keys()) advance(rows.getJSONObject(key),now)
            }
            else -> refreshPast(rows,now)
        }
        save(c,rows)
    }
}
