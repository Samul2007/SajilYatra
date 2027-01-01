package com.example.sajilyatra.sajilyatra

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID
import java.util.concurrent.Executors
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/** One active trip. Alarms refresh traffic about every 15 minutes and at leave time.
 * Android may defer these in Doze. No exact-alarm permission is required.
 */
object TrafficLeaveAlerts {
    private const val PREFS = "traffic_leave_alert"
    private const val PLAN = "plan"
    private const val CHANNEL = "traffic_leave"
    private const val NOTIFICATION = 4821
    private const val PERMISSION = 4822
    private const val REFRESH_MS = 15 * 60 * 1000L
    private const val RETRY_MS = 5 * 60 * 1000L
    private val lock = Any()
    private val executor = Executors.newSingleThreadExecutor()
    private var permissionResult: MethodChannel.Result? = null

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun plan(context: Context): JSONObject? =
        try { prefs(context).getString(PLAN, null)?.let { JSONObject(it) } }
        catch (_: Exception) { null }

    private fun notificationsAllowed(context: Context): Boolean {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return (Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED) &&
            (Build.VERSION.SDK_INT < 24 || manager.areNotificationsEnabled())
    }

    fun attach(activity: MainActivity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "sajilyatra/traffic_leave").setMethodCallHandler { call, result ->
            when (call.method) {
                "getLocalKey" -> result.success(BuildConfig.TOMTOM_API_KEY)
                "permission" -> {
                    if (notificationsAllowed(activity)) result.success(true)
                    else if (Build.VERSION.SDK_INT >= 33 && permissionResult == null) {
                        permissionResult = result
                        ActivityCompat.requestPermissions(activity,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION)
                    } else result.success(false)
                }
                "get" -> result.success(plan(activity)?.toString())
                "schedule" -> {
                    try {
                        check(notificationsAllowed(activity)) { "Notifications are disabled" }
                        val p = JSONObject(call.arguments as String)
                        val uri = Uri.parse(p.getString("trafficUrl"))
                        require(uri.scheme == "https" && uri.host == "api.tomtom.com" &&
                            uri.path?.startsWith("/routing/1/calculateRoute/") == true)
                        require(p.getLong("arrivalMs") > System.currentTimeMillis())
                        p.put("_id", UUID.randomUUID().toString())
                        synchronized(lock) {
                            prefs(activity).edit().putString(PLAN, p.toString()).commit()
                            arm(activity, min(p.getLong("leaveMs"), System.currentTimeMillis() + REFRESH_MS))
                        }
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("schedule_failed", "Could not schedule the alert", null)
                    }
                }
                "cancel" -> {
                    synchronized(lock) { clear(activity) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun onPermissionResult(activity: Context, requestCode: Int) {
        if (requestCode != PERMISSION) return
        val result = permissionResult
        permissionResult = null
        result?.success(notificationsAllowed(activity))
    }

    private fun alarmIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(context, 4820,
            Intent(context, TrafficLeaveReceiver::class.java).setAction("sajilyatra.TRAFFIC_LEAVE"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun arm(context: Context, at: Long) {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,
            max(System.currentTimeMillis() + 1000, at), alarmIntent(context))
    }

    private fun clear(context: Context) {
        prefs(context).edit().remove(PLAN).commit()
        (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(alarmIntent(context))
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(NOTIFICATION)
    }

    private fun trafficSeconds(url: String): Int {
        val uri = Uri.parse(url)
        require(uri.scheme == "https" && uri.host == "api.tomtom.com" &&
            uri.path?.startsWith("/routing/1/calculateRoute/") == true)
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.instanceFollowRedirects = false
        connection.connectTimeout = 4000
        connection.readTimeout = 4000
        return try {
            require(connection.responseCode == 200)
            val json = connection.inputStream.bufferedReader().use { it.readText() }
            val seconds = JSONObject(json).getJSONArray("routes").getJSONObject(0)
                .getJSONObject("summary").getDouble("travelTimeInSeconds")
            require(seconds > 0 && seconds < 86400)
            ceil(seconds).toInt()
        } finally { connection.disconnect() }
    }

    fun refresh(context: Context) {
        val snapshot = synchronized(lock) { plan(context) } ?: return
        val seconds = try { trafficSeconds(snapshot.getString("trafficUrl")) }
            catch (_: Exception) { null }
        synchronized(lock) {
            val current = plan(context) ?: return
            if (current.optString("_id") != snapshot.optString("_id")) return
            val now = System.currentTimeMillis()
            val arrival = current.getLong("arrivalMs")
            if (now > arrival + 15 * 60 * 1000L) {
                clear(context)
                return
            }
            if (seconds != null) {
                val total = ceil(seconds * 1.15).toLong() +
                    (current.getLong("walkingMinutes") + current.getLong("waitingMinutes")) * 60
                current.put("trafficSeconds", seconds)
                current.put("checkedMs", now)
                current.put("leaveMs", arrival - total * 1000)
                prefs(context).edit().putString(PLAN, current.toString()).commit()
            }
            val leave = current.getLong("leaveMs")
            if (leave <= now) {
                if (notificationsAllowed(context)) notify(context, current, seconds == null)
                // The notification is one shot. Keep it visible until dismissed.
                prefs(context).edit().remove(PLAN).commit()
            } else {
                arm(context, min(leave, now + if (seconds == null) RETRY_MS else REFRESH_MS))
            }
        }
    }

    private fun notify(context: Context, plan: JSONObject, stale: Boolean) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(
                CHANNEL, "Traffic leave alerts", NotificationManager.IMPORTANCE_HIGH))
        }
        val open = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val tap = PendingIntent.getActivity(context, NOTIFICATION, open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL)
            else Notification.Builder(context)
        builder.setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(plan.getString("title"))
            .setContentText(plan.getString("body"))
            .setStyle(Notification.BigTextStyle().bigText(plan.getString("body")))
            .setContentIntent(tap).setAutoCancel(true)
        if (stale) builder.setSubText("Using the last traffic estimate")
        try { manager.notify(NOTIFICATION, builder.build()) } catch (_: SecurityException) {}
    }

    fun receive(context: Context, finish: () -> Unit) {
        executor.execute {
            try { refresh(context.applicationContext) } finally { finish() }
        }
    }
}

class TrafficLeaveReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        TrafficLeaveAlerts.receive(context) { pending.finish() }
    }
}
