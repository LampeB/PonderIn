package com.lampeb.ponderin

import android.content.Context
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Tells Dart when the phone starts or stops ringing or being in a call, while a
 * hands-free session watches. It reads the audio mode, which needs no
 * permission, unlike the call state. The mode is polled: Android announces its
 * changes only since version 12. A phone set to silent may not report its
 * ringing, only the call once answered.
 */
internal class PhoneCallMonitor(context: Context, messenger: BinaryMessenger) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val channel = MethodChannel(messenger, "ponderin/phone_call")
    private val main = Handler(Looper.getMainLooper())
    private var active = false

    private val poll = object : Runnable {
        override fun run() {
            val now = audio.mode in CALL_MODES
            if (now != active) {
                active = now
                channel.invokeMethod("changed", now)
            }
            main.postDelayed(this, POLL_MS)
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "watch" -> {
                    unwatch()
                    main.post(poll)
                    result.success(null)
                }
                "unwatch" -> {
                    unwatch()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun dispose() {
        unwatch()
        channel.setMethodCallHandler(null)
    }

    private fun unwatch() {
        main.removeCallbacks(poll)
        active = false
    }

    private companion object {
        const val POLL_MS = 500L
        val CALL_MODES = setOf(
            AudioManager.MODE_RINGTONE,
            AudioManager.MODE_IN_CALL,
            AudioManager.MODE_IN_COMMUNICATION,
        )
    }
}
