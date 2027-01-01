package com.example.sajilyatra.sajilyatra

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import androidx.core.app.NotificationCompat

/**
 * Rings and vibrates like an alarm clock and posts "your stop is near", for
 * "wake me before my stop".
 */
object AlarmPlayer {
    private const val MAX_MS = 60_000L
    private const val CHANNEL_ID = "stop_near"
    private const val NOTIFICATION_ID = 4714
    private val handler = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var vibrator: Vibrator? = null

    fun start(context: Context, title: String?, text: String?) {
        val app = context.applicationContext
        silence()
        handler.postDelayed({ silence() }, MAX_MS) // the notification stays
        notify(app, title, text)

        @Suppress("DEPRECATION")
        val v = app.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        vibrator = v
        try {
            // An alarm may vibrate while the app is in the background.
            val pattern = longArrayOf(0, 700, 400)
            @Suppress("DEPRECATION")
            if (Build.VERSION.SDK_INT >= 26) {
                v?.vibrate(VibrationEffect.createWaveform(pattern, 0), attributes())
            } else {
                v?.vibrate(pattern, 0, attributes())
            }
        } catch (e: Exception) {
        }

        val sound = RingtoneManager.getActualDefaultRingtoneUri(app, RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val p = MediaPlayer()
        try {
            p.setAudioAttributes(attributes())
            p.setDataSource(app, sound)
            p.isLooping = true
            p.setWakeMode(app, PowerManager.PARTIAL_WAKE_LOCK)
            p.prepare()
            p.start()
            player = p
        } catch (e: Exception) {
            p.release() // no sound on this phone: the vibration goes on
        }
    }

    /** The alarm was switched off: quiet, and the notification goes too. */
    fun stop(context: Context) {
        silence()
        manager(context).cancel(NOTIFICATION_ID)
    }

    private fun manager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun notify(app: Context, title: String?, text: String?) {
        if (title == null) return
        try {
            if (Build.VERSION.SDK_INT >= 26) {
                val channel = NotificationChannel(
                    CHANNEL_ID, "Your stop is near", NotificationManager.IMPORTANCE_HIGH
                )
                channel.setSound(null, null) // the alarm makes the noise
                channel.enableVibration(false)
                channel.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                manager(app).createNotificationChannel(channel)
            }
            val open = app.packageManager.getLaunchIntentForPackage(app.packageName)
            val notification = NotificationCompat.Builder(app, CHANNEL_ID)
                .setSmallIcon(app.applicationInfo.icon)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setContentIntent(open?.let {
                    PendingIntent.getActivity(app, 0, it, PendingIntent.FLAG_IMMUTABLE)
                })
                .setAutoCancel(true)
                .build()
            manager(app).notify(NOTIFICATION_ID, notification)
        } catch (e: Exception) {
            // No notification: it still rings.
        }
    }

    private fun silence() {
        handler.removeCallbacksAndMessages(null)
        try {
            vibrator?.cancel()
        } catch (e: Exception) {
        }
        vibrator = null
        player?.release()
        player = null
    }

    private fun attributes() = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()
}
