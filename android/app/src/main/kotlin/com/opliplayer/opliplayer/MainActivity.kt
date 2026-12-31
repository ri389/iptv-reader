package com.opliplayer.opliplayer

import android.app.UiModeManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Android frames the whole app as soon as a key of a remote or of a
        // keyboard is used; the app shows its own focus.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            findViewById<View>(FLUTTER_VIEW_ID)?.defaultFocusHighlightEnabled = false
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "opliplayer/platform")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTv" -> result.success(isTv())
                    "deviceName" -> result.success(deviceName())
                    // Follows the phone when it is turned over, even with the
                    // system's auto-rotation off. Flutter's own landscape
                    // orientations stay on one side in that case.
                    "sensorLandscape" -> {
                        requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                        result.success(null)
                    }
                    "openExternal" -> {
                        val url = call.argument<String>("url")
                        if (url == null) {
                            result.success(false)
                        } else {
                            result.success(openExternal(url, call.argument<String>("title")))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** The name the user gave to the device, else its model. */
    private fun deviceName(): String =
        Settings.Global.getString(contentResolver, Settings.Global.DEVICE_NAME)?.takeIf { it.isNotBlank() }
            ?: Build.MODEL

    private fun isTv(): Boolean {
        val uiMode = getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
        return uiMode.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
    }

    /** Opens the stream in VLC, MX Player or any installed video app (LEC-19). */
    private fun openExternal(url: String, title: String?): Boolean {
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(Uri.parse(url), "video/*")
            if (title != null) putExtra("title", title)
        }
        return try {
            startActivity(Intent.createChooser(intent, title ?: "Video"))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }
}
