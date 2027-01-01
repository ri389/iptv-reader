package com.opliplayer.opliplayer

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Insets
import android.hardware.display.DisplayManager
import android.os.Build
import android.util.DisplayMetrics
import android.view.Display
import android.view.View
import android.view.WindowInsets
import android.widget.FrameLayout
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Many TVs draw every app in 1280 x 720, or less, and enlarge the result to
 * their panel: texts and posters look blocky. Only what has a surface of its
 * own, such as a video or the view of Flutter, can use the real pixels.
 *
 * The app is therefore laid out larger and shown reduced by the same factor:
 * same size on screen, with all the pixels of the panel up to 1080p.
 */
class SharpScreen private constructor(
    /** What Android gives to the apps. */
    val uiWidth: Int,
    val uiHeight: Int,
    private val uiDensity: Int,
    /** What the panel shows. */
    val panelWidth: Int,
    val panelHeight: Int,
    /** Sharper mode of the display to ask for, or 0. */
    val modeId: Int,
) {
    /** Width the app is drawn at. */
    val width: Int = if (uiWidth > uiHeight) uiWidth.coerceAtLeast(min(panelWidth, FULL_HD)) else uiWidth

    val sharpened: Boolean get() = width > uiWidth

    /** Keeps everything as large as Android intended. */
    val density: Int = (uiDensity * width.toDouble() / uiWidth).roundToInt()

    fun describe(view: View?): Map<String, Any> = mapOf(
        "width" to (view?.width ?: 0),
        "height" to (view?.height ?: 0),
        "uiWidth" to uiWidth,
        "uiHeight" to uiHeight,
        "panelWidth" to panelWidth,
        "panelHeight" to panelHeight,
        "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: ""),
    )

    companion object {
        private const val FULL_HD = 1920

        fun of(context: Context): SharpScreen? {
            // That of the activity cannot be used while its context is being set.
            val application = context.applicationContext ?: context
            val manager = application.getSystemService(Context.DISPLAY_SERVICE) as? DisplayManager
            val display = manager?.getDisplay(Display.DEFAULT_DISPLAY) ?: return null
            val metrics = DisplayMetrics()
            @Suppress("DEPRECATION")
            display.getRealMetrics(metrics)
            if (metrics.widthPixels <= 0 || metrics.heightPixels <= 0) return null
            val current = display.mode
            val better = if (current.physicalWidth >= FULL_HD) {
                null
            } else {
                display.supportedModes
                    .filter { it.physicalWidth == FULL_HD && it.refreshRate > current.refreshRate - 1 }
                    .minByOrNull { it.refreshRate }
            }
            val panel = better ?: current
            return SharpScreen(
                metrics.widthPixels,
                metrics.heightPixels,
                metrics.densityDpi,
                panel.physicalWidth,
                panel.physicalHeight,
                better?.modeId ?: 0,
            )
        }
    }
}

/** Lays [content] out [target] pixels wide and shows it reduced to this view. */
@SuppressLint("ViewConstructor")
class SharpFrame(context: Context, private val content: View, private val target: Int) : FrameLayout(context) {
    init {
        addView(content, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        content.pivotX = 0f
        content.pivotY = 0f
    }

    private fun factor(width: Int): Float = if (width in 1 until target) target.toFloat() / width else 1f

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val w = MeasureSpec.getSize(widthMeasureSpec)
        val h = MeasureSpec.getSize(heightMeasureSpec)
        val f = factor(w)
        content.measure(
            MeasureSpec.makeMeasureSpec((w * f).roundToInt(), MeasureSpec.EXACTLY),
            MeasureSpec.makeMeasureSpec((h * f).roundToInt(), MeasureSpec.EXACTLY),
        )
        setMeasuredDimension(w, h)
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        val f = factor(right - left)
        content.layout(0, 0, content.measuredWidth, content.measuredHeight)
        content.scaleX = 1 / f
        content.scaleY = 1 / f
    }

    /** The keyboard takes as much room in the larger layout. */
    override fun dispatchApplyWindowInsets(insets: WindowInsets): WindowInsets {
        val f = factor(width)
        if (f == 1f || Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return super.dispatchApplyWindowInsets(insets)
        val larger = WindowInsets.Builder(insets)
        for (type in listOf(WindowInsets.Type.ime(), WindowInsets.Type.statusBars(), WindowInsets.Type.navigationBars())) {
            val i = insets.getInsets(type)
            larger.setInsets(
                type,
                Insets.of((i.left * f).roundToInt(), (i.top * f).roundToInt(), (i.right * f).roundToInt(), (i.bottom * f).roundToInt()),
            )
        }
        return super.dispatchApplyWindowInsets(larger.build())
    }
}
