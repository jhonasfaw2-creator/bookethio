package com.example.ethio_booking

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createBookingsChannel()
    }

    /**
     * The channel the server's pushes name (android.notification.channel_id = "bookings").
     * High importance, so booking news shows as a heads-up alert. Creating it again is a no-op.
     * https://developer.android.com/develop/ui/views/notifications/channels
     */
    private fun createBookingsChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "bookings",
            "Bookings",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply { description = "Booking requests, confirmations, changes and reminders" }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
