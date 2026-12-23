package com.example.comunidad_universitaria

import android.content.Context
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var videoCompressor: ZanateVideoCompressor? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        videoCompressor = ZanateVideoCompressor(
            context = applicationContext,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
        )
    }

    override fun onDestroy() {
        videoCompressor?.dispose()
        videoCompressor = null
        super.onDestroy()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isDark = prefs.getBoolean("flutter.usac_theme_mode", false)
        val splashBgColor = if (isDark) 0xFF0B0D10.toInt() else 0xFFFFFFFF.toInt()

        super.onCreate(savedInstanceState)

        window.setBackgroundDrawable(ColorDrawable(splashBgColor))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { splashScreenView ->
                splashScreenView.setBackgroundColor(splashBgColor)
                splashScreenView.remove()
            }
        }
    }
}
