package com.ezzydelivery.driver

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // Back on the first page. Closing the activity would also stop the on-duty
    // location service, so the app goes to the background instead, as with Home.
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Customer names, addresses, phones and delivery codes are on screen, so
        // block screenshots, screen recording and the recent-apps thumbnail. The
        // whole app is treated as secure content.
        //
        // TEMPORARY (dev): FLAG_SECURE is gated to RELEASE builds only, so debug
        // builds can be screenshotted / screen-driven while developing. Release
        // builds (non-debuggable) still get it, so production stays protected.
        // TODO(pre-production): before the final production release, review this
        //   gate — decide whether to drop it so ALL builds are secured, and
        //   confirm the shipped release build has FLAG_SECURE active. Tracked in
        //   docs/FLUTTER_TODO.md ("Pre-production checklist").
        val isDebuggable = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (!isDebuggable) {
            window.setFlags(
                WindowManager.LayoutParams.FLAG_SECURE,
                WindowManager.LayoutParams.FLAG_SECURE,
            )
        }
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
