package ir.taranomhamdeli.taranom_hamdeli

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.Ringtone
import android.media.AudioManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null

    private var soundResult: MethodChannel.Result? = null
    private var preview: Ringtone? = null
    private var studyChannel: MethodChannel? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.action == PlanAlarm.START_STUDY) studyChannel?.invokeMethod("ready",null)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == 453) {
            val selected = data?.data
            try {
                if (resultCode == RESULT_OK && selected != null && selected.scheme == "content") {
                    contentResolver.takePersistableUriPermission(selected, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    if(RingtoneManager.getRingtone(this,selected)==null)throw IllegalArgumentException()
                    PlanAlarm.setOptions(this,PlanAlarm.enabled(this),selected.toString())
                }
                soundResult?.success(PlanAlarm.sound(this))
            } catch (_:Exception){soundResult?.error("clip","Audio unavailable",null)}
            soundResult=null
            return
        }
        if (requestCode != 451) { super.onActivityResult(requestCode, resultCode, data); return }
        val uri: Uri? = data?.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        if (resultCode == RESULT_OK && uri != null && uri.scheme == "content") {
            PlanAlarm.setOptions(this, PlanAlarm.enabled(this), uri.toString())
        }
        soundResult?.success(PlanAlarm.sound(this))
        soundResult = null
    }
    override fun onStop() {
        preview?.stop()
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        studyChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,"apex360/studyLaunch").apply {
            setMethodCallHandler { call, result ->
                val launch = this@MainActivity.intent
                if (call.method != "take") result.notImplemented()
                else if (launch?.action != PlanAlarm.START_STUDY) result.success(null)
                else {
                    val token = launch.getStringExtra("handle") ?: ""
                    val match = PlanAlarm.takeStart(this@MainActivity,token,call.arguments as? String ?: "")
                    if (match != null) launch.removeExtra("handle")
                    result.success(match)
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "apex360/focus").setMethodCallHandler { call, result ->
            val alarms = getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val notifications = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            when (call.method) {
                "planReplace" -> {
                    PlanAlarm.replace(this, call.argument<String>("scope")!!, call.argument<String>("source")!!,
                        call.argument<List<Map<String, Any?>>>("slots") ?: emptyList())
                    val notices = getSharedPreferences("apex_plan_alarm", Context.MODE_PRIVATE)
                    if (Build.VERSION.SDK_INT >= 33 && PlanAlarm.enabled(this) && !notices.getBoolean("asked",false)
                        && !call.argument<List<*>>("slots").isNullOrEmpty() && permissionResult == null
                        && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        notices.edit().putBoolean("asked",true).apply()
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS),452)
                    }
                    result.success(null)
                }
                "planStarted" -> {
                    PlanAlarm.started(this, call.argument<String>("scope")!!, call.argument<String>("id")!!,
                        call.argument<Number>("start")!!.toLong(), call.argument<String>("focusScope")!!, call.argument<Boolean>("completed") == true)
                    result.success(null)
                }
                 "planOptions" -> result.success(mapOf(
                    "alarm" to PlanAlarm.ringing(this),
                    "alarmMuted" to (getSystemService(AudioManager::class.java).getStreamVolume(AudioManager.STREAM_ALARM)==0),
                    "silent" to (getSystemService(AudioManager::class.java).ringerMode!=AudioManager.RINGER_MODE_NORMAL),
                    "dnd" to (notifications.currentInterruptionFilter!=NotificationManager.INTERRUPTION_FILTER_ALL),
                    "enabled" to PlanAlarm.enabled(this), "before" to PlanAlarm.before(this),
                    "late" to PlanAlarm.late(this), "reviewHour" to PlanAlarm.reviewHour(this), "sound" to PlanAlarm.sound(this),
                    "allowed" to PlanAlarm.allowed(this), "exact" to (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms())))
                "planSet" -> {
                    preview?.stop()
                    PlanAlarm.setOptions(this, call.argument<Boolean>("enabled")!!, call.argument<String>("sound")!!,
                        call.argument<Int>("before") ?: PlanAlarm.before(this),
                        call.argument<Int>("late") ?: PlanAlarm.late(this),
                        call.argument<Int>("reviewHour") ?: PlanAlarm.reviewHour(this),
                        call.argument<Boolean>("alarm") ?: PlanAlarm.ringing(this))
                    result.success(null)
                }
                "voiceFile" -> {
                    val picker=Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("audio/*").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                    try {
                        if(soundResult!=null)throw IllegalStateException()
                        startActivityForResult(picker,453)
                        soundResult=result
                    }catch(_:RuntimeException){result.error("clip","Audio picker unavailable",null)}
                }
                "planSound" -> {
                    val picker = Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
                        .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_NOTIFICATION)
                        .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                        .putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, PlanAlarm.uri(this))
                    try {
                        if (soundResult != null) throw IllegalStateException()
                        startActivityForResult(picker,451)
                        soundResult = result
                    } catch (_: RuntimeException) { result.error("sound","Sound picker unavailable",null) }
                }
                "planPreview" -> {
                    preview?.stop()
                    try {
                        val uri = PlanAlarm.uri(this)
                        preview = if (uri == null) null else RingtoneManager.getRingtone(this,uri)
                        preview?.audioAttributes=PlanAlarm.attributes(this)
                        preview?.play()
                        result.success(preview?.isPlaying == true)
                    } catch (_: RuntimeException) {
                        preview = null
                        result.success(false)
                    }
                }
                "studyStatus", "studyUpdate" -> {
                    val scope = call.argument<String>("scope")
                    if (scope.isNullOrEmpty()) {
                        result.error("scope", "Missing account scope", null)
                    } else if (call.method == "studyStatus") {
                        result.success(StudyReminder.next(this, scope))
                    } else {
                        try {
                            result.success(StudyReminder.update(this, scope, call.argument<Number>("at")?.toLong()))
                        } catch (e: RuntimeException) {
                            result.error("schedule", "Unable to update reminder", null)
                        }
                    }
                }
                "permission" -> {
                    FocusReminder.channel(this)
                    if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        if (permissionResult != null) {
                            result.success(false)
                        } else {
                            permissionResult = result
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 421)
                        }
                    } else {
                        result.success(FocusReminder.enabled(this))
                    }
                }
                "settings" -> {
                    val intent = if (Build.VERSION.SDK_INT >= 31 && PlanAlarm.allowed(this) && !alarms.canScheduleExactAlarms()) {
                        Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:" + packageName))
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + packageName))
                    }
                    startActivity(intent)
                    result.success(null)
                }
                "update" -> {
                    val scope = call.argument<String>("scope")
                    if (scope == null) {
                        result.error("scope", "Missing timer scope", null)
                        return@setMethodCallHandler
                    }
                    val intent = Intent(this, FocusReminder::class.java).setData(
                        Uri.Builder().scheme("apex-focus").authority("timer").appendPath(scope).build())
                    val pending = PendingIntent.getBroadcast(this, 0, intent,
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                    val at = call.argument<Number>("at")?.toLong()
                    PlanAlarm.cancelRepeat(this,intent,42)
                    PlanAlarm.focusDeadline(this, scope, at)
                    if (at == null) {
                        alarms.cancel(pending)
                        notifications.cancel(intent.dataString, 42)
                        result.success("off")
                    } else {
                        FocusReminder.channel(this)
                        var exact = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
                        if (exact) {
                            try {
                                PlanAlarm.exact(this,alarms,at,pending)
                            } catch (denied: SecurityException) {
                                exact = false
                            }
                        }
                        if (!exact) alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
                        result.success(if (!FocusReminder.enabled(this)) "denied" else if (exact) "exact" else "approx")
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 421) {
            permissionResult?.success(FocusReminder.enabled(this))
            permissionResult = null
        }
    }
}
