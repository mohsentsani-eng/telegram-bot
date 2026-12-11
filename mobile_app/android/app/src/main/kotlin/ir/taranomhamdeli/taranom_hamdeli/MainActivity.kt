package ir.taranomhamdeli.taranom_hamdeli

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "apex360/focus").setMethodCallHandler { call, result ->
            val alarms = getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val notifications = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            when (call.method) {
                "studyStatus", "studyUpdate" -> {
                    val scope = call.argument<String>("scope")
                    if (scope.isNullOrEmpty()) {
                        result.error("scope", "Missing account scope", null)
                    } else if (call.method == "studyStatus") {
                        result.success(StudyReminder.next(this, scope))
                    } else {
                        try {
                            result.success(StudyReminder.update(this, scope, call.argument<Number>("at")?.toLong(), call.argument<Boolean>("voice") == true))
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
                    val intent = if (Build.VERSION.SDK_INT >= 31 && FocusReminder.enabled(this) && !alarms.canScheduleExactAlarms()) {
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
                    if (at == null) {
                        alarms.cancel(pending)
                        notifications.cancel(intent.dataString, 42)
                        result.success("off")
                    } else {
                        FocusReminder.channel(this)
                        var exact = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
                        if (exact) {
                            try {
                                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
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
