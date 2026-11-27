package ch.bbcag.bbc_student

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import ch.bbcag.student.R
import org.json.JSONObject

object EtwaLockLiveCardManager {
    private const val LEGACY_CHANNEL_ID = "etwa_lock_live_card"
    private const val CHANNEL_ID = "etwa_lock_live_card_v2"
    private const val CHANNEL_NAME = "Lock Screen Live-Karte"
    private const val NOTIFICATION_ID = 900404

    fun sync(context: Context, root: JSONObject) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        try {
            manager.deleteNotificationChannel(LEGACY_CHANNEL_ID)
        } catch (_: Throwable) {
        }
        val lock = root.optJSONObject("lockScreen") ?: JSONObject()
        val enabled = lock.optBoolean("liveCardEnabled", false)
        if (!enabled) {
            manager.cancel(NOTIFICATION_ID)
            return
        }

        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = "Zeigt nächsten SBB-Zug und Termin ruhig auf dem Sperrbildschirm."
            lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
            setShowBadge(false)
            setSound(null, null)
            enableVibration(false)
        }
        manager.createNotificationChannel(channel)

        val header = lock.optString("liveCardHeader", "Etwa Time · Live")
        val title = lock.optString("liveCardTitle", "Etwa Time bereit")
        val subtitle = lock.optString("liveCardSubtitle", "")
        val right = lock.optString("liveCardRight", "")
        val subLine = if (right.isNotEmpty() && subtitle.isNotEmpty()) {
            "$right · $subtitle"
        } else if (right.isNotEmpty()) {
            right
        } else {
            subtitle
        }

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            data = Uri.parse("bbcstudent://tab/dashboard")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            NOTIFICATION_ID,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_etwa_tilde)
            .setSubText(header)
            .setContentTitle(title)
            .setContentText(subLine)
            .setStyle(NotificationCompat.BigTextStyle().bigText(subLine).setBigContentTitle(title))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setColor(0xFF7E78C9.toInt())
            .setContentIntent(pendingIntent)
            .build()

        manager.notify(NOTIFICATION_ID, notification)
    }
}
