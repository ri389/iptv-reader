package com.opliplayer.opliplayer

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.lang.reflect.Method

/**
 * Surfaces that the video decoder of the device fills itself, for TVs whose
 * graphics chip is too slow to draw every picture first.
 *
 * libmpv takes the surface as a JNI global reference, which only the helper
 * that comes with it can make.
 */
class DirectVideo(messenger: BinaryMessenger, private val textures: TextureRegistry) {
    private val channel = MethodChannel(messenger, "opliplayer/video")
    private val main = Handler(Looper.getMainLooper())
    private val open = HashMap<Long, Output>()

    private val helper = Class.forName("com.alexmercerind.mediakitandroidhelper.MediaKitAndroidHelper")
    private val newRef: Method =
        helper.getDeclaredMethod("newGlobalObjectRef", Any::class.java).apply { isAccessible = true }
    private val deleteRef: Method =
        helper.getDeclaredMethod("deleteGlobalObjectRef", Long::class.javaPrimitiveType).apply { isAccessible = true }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> try {
                    val output = Output()
                    open[output.id] = output
                    result.success(mapOf("id" to output.id, "surface" to output.surface))
                } catch (e: Exception) {
                    result.error("surface", e.message, null)
                }
                "close" -> {
                    open.remove(call.arguments<Number>()!!.toLong())?.close()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        open.values.forEach { it.close() }
        open.clear()
    }

    private inner class Output : TextureRegistry.SurfaceProducer.Callback {
        private val producer = textures.createSurfaceProducer().apply {
            // The decoder gives its pictures their own size.
            setSize(1920, 1080)
        }
        val id: Long = producer.id()
        var surface: Long = newRef.invoke(null, producer.surface) as Long
            private set

        init {
            producer.setCallback(this)
        }

        /** The app comes back: Android had taken the surface away. */
        override fun onSurfaceAvailable() {
            if (surface != 0L) return
            surface = newRef.invoke(null, producer.surface) as Long
            tell()
        }

        override fun onSurfaceCleanup() {
            drop()
            tell()
        }

        private fun tell() = channel.invokeMethod("surface", mapOf("id" to id, "surface" to surface))

        /** The player may still hold the reference for a moment. */
        private fun drop() {
            val old = surface
            surface = 0L
            if (old != 0L) main.postDelayed({ deleteRef.invoke(null, old) }, 5000)
        }

        fun close() {
            producer.setCallback(null)
            drop()
            producer.release()
        }
    }
}
