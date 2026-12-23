package com.ezzydelivery.driver

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Customer names, addresses, phones and delivery codes are on screen, so
        // block screenshots, screen recording and the recent-apps thumbnail. The
        // whole app is treated as secure content.
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
        // The backend sends "New order assigned" to this channel (driver_api/push.py):
        // high importance makes it sound and pop up while the app is closed.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel("orders", "New orders", NotificationManager.IMPORTANCE_HIGH)
            channel.description = "When the office assigns you an order"
            channel.enableVibration(true)
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }
}
