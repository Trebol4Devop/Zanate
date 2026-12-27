package com.example.comunidad_universitaria

import android.content.Context
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.core.view.WindowInsetsControllerCompat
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

    @Suppress("DEPRECATION")
    private fun applySystemBarsTheme(isDark: Boolean) {
        val navBarColor = if (isDark) 0xFF14181F.toInt() else 0xFFFFFFFF.toInt()
        window.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS)
        window.clearFlags(WindowManager.LayoutParams.FLAG_TRANSLUCENT_NAVIGATION)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = navBarColor
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
        }
        val controller = WindowInsetsControllerCompat(window, window.decorView)
        controller.isAppearanceLightStatusBars = !isDark
        controller.isAppearanceLightNavigationBars = !isDark
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isDark = prefs.getBoolean("flutter.usac_theme_mode", false)
        val splashBgColor = if (isDark) 0xFF0B0D10.toInt() else 0xFFFFFFFF.toInt()

        super.onCreate(savedInstanceState)

        window.setBackgroundDrawable(ColorDrawable(splashBgColor))
        applySystemBarsTheme(isDark)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { splashScreenView ->
                splashScreenView.setBackgroundColor(splashBgColor)
                splashScreenView.remove()
            }
        }
    }
}
