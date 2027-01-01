package com.opliplayer.opliplayer

import android.app.PictureInPictureParams
import android.app.UiModeManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.StatFs
import android.provider.Settings
import android.util.Rational
import android.view.InputDevice
import android.view.View
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var video: DirectVideo? = null
    private var screen: SharpScreen? = null
    private val background = Executors.newSingleThreadExecutor()

    /** Link of the home screen row that opened the app, until it is asked for. */
    private var pendingLink: String? = null

    override fun attachBaseContext(base: Context) {
        val found = if (isTv(base)) SharpScreen.of(base) else null
        screen = found
        super.attachBaseContext(
            if (found == null || !found.sharpened) {
                base
            } else {
                base.createConfigurationContext(Configuration().apply { densityDpi = found.density })
            },
        )
    }

    /** Called by Flutter with its view. */
    override fun setContentView(view: View) {
        val sharp = screen?.takeIf { it.sharpened }
        super.setContentView(if (sharp == null) view else SharpFrame(this, view, sharp.width))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        screen?.modeId?.takeIf { it != 0 }?.let { mode ->
            window.attributes = window.attributes.apply { preferredDisplayModeId = mode }
        }
        // Android frames the whole app as soon as a key of a remote or of a
        // keyboard is used; the app shows its own focus.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            findViewById<View>(FLUTTER_VIEW_ID)?.defaultFocusHighlightEnabled = false
        }
        if (savedInstanceState == null) pendingLink = link(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        link(intent)?.let { channel?.invokeMethod("link", it) }
    }

    private fun link(intent: Intent?): String? = intent?.data?.takeIf { it.scheme == "iptvreader" }?.toString()

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("pip", isInPictureInPictureMode)
    }

    override fun onDestroy() {
        channel = null
        video?.dispose()
        video = null
        background.shutdown()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        video = DirectVideo(flutterEngine.dartExecutor.binaryMessenger, flutterEngine.renderer)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "opliplayer/platform")
        channel!!
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTv" -> result.success(isTv(this))
                    "screen" -> result.success(screen?.describe(findViewById(FLUTTER_VIEW_ID)))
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
                    "takeLink" -> {
                        result.success(pendingLink)
                        pendingLink = null
                    }
                    "onMobileData" -> result.success(onMobileData())
                    "brightness" -> result.success(brightness())
                    // For this window only: the setting of the phone is not touched.
                    "setBrightness" -> {
                        window.attributes = window.attributes.apply {
                            screenBrightness = call.arguments<Double>()?.toFloat() ?: -1f
                        }
                        result.success(null)
                    }
                    "canPip" -> result.success(canPip())
                    "enterPip" -> result.success(enterPip(call.arguments<Double>() ?: (16.0 / 9)))
                    "freeSpace" -> result.success(
                        runCatching { StatFs(call.arguments<String>()).availableBytes }.getOrNull(),
                    )
                    "downloading" -> {
                        DownloadKeepAlive.show(
                            applicationContext,
                            call.argument<String>("title") ?: "",
                            call.argument<Int>("percent") ?: -1,
                            call.argument<String>("channel") ?: "Downloads",
                        )
                        result.success(null)
                    }
                    "downloadsDone" -> {
                        DownloadKeepAlive.stop(applicationContext)
                        result.success(null)
                    }
                    "watchNext" -> {
                        val items = call.arguments<List<Map<String, Any?>>>() ?: emptyList()
                        background.execute { WatchNext.publish(applicationContext, items) }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun onMobileData(): Boolean {
        val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val network = manager.getNetworkCapabilities(manager.activeNetwork) ?: return false
        return network.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)
    }

    /** From 0 to 1: that of the window, else that of the phone. */
    private fun brightness(): Double {
        val own = window.attributes.screenBrightness
        if (own >= 0) return own.toDouble()
        val system = Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS, 128)
        return (system / 255.0).coerceIn(0.0, 1.0)
    }

    private fun canPip(): Boolean = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
        packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    private fun enterPip(aspect: Double): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !canPip()) return false
        // Android refuses anything thinner or taller.
        val ratio = Rational((aspect.coerceIn(0.42, 2.39) * 1000).toInt(), 1000)
        return try {
            enterPictureInPictureMode(PictureInPictureParams.Builder().setAspectRatio(ratio).build())
        } catch (e: IllegalStateException) {
            false
        }
    }

    /** The name the user gave to the device, else its model. */
    private fun deviceName(): String =
        Settings.Global.getString(contentResolver, Settings.Global.DEVICE_NAME)?.takeIf { it.isNotBlank() }
            ?: Build.MODEL

    private fun isTv(context: Context): Boolean {
        val uiMode = context.getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
        val features = context.packageManager
        return uiMode.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION ||
            features.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
            (!hasBattery(context) && !hasTouchscreen() && !features.hasSystemFeature(PackageManager.FEATURE_PC))
    }

    // Many televisions and boxes run a plain Android that does not declare
    // itself as Android TV: they are known by what they lack. The hardware is
    // asked, since such systems often claim a touchscreen they do not have.

    private fun hasBattery(context: Context): Boolean =
        context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            ?.getBooleanExtra(BatteryManager.EXTRA_PRESENT, true) ?: true

    private fun hasTouchscreen(): Boolean = InputDevice.getDeviceIds().any { id ->
        val device = InputDevice.getDevice(id)
        device != null && !device.isVirtual && device.supportsSource(InputDevice.SOURCE_TOUCHSCREEN)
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
