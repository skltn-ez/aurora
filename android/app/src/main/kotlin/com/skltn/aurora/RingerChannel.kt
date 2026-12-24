package com.skltn.aurora

import android.content.Context
import android.media.AudioManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The phone's ringer mode on `com.skltn.aurora/ringer`. Aurora reads nothing
 * aloud while the phone is silent or vibrating. A missing or failing audio
 * service answers "unknown", which callers treat as not silent.
 */
class RingerChannel(private val context: Context) : MethodChannel.MethodCallHandler {

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ringerMode" -> result.success(ringerMode())
            else -> result.notImplemented()
        }
    }

    private fun ringerMode(): String = try {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        when (audio?.ringerMode) {
            AudioManager.RINGER_MODE_SILENT -> "silent"
            AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
            AudioManager.RINGER_MODE_NORMAL -> "normal"
            else -> "unknown"
        }
    } catch (_: Exception) {
        "unknown"
    }

    companion object {
        private const val CHANNEL = "com.skltn.aurora/ringer"
    }
}
