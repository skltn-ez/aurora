package com.skltn.aurora

import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The native half of "Use on your computer", on
 * `com.skltn.aurora/computer_service`. Dart starts, updates and stops
 * [ComputerLinkService] through it; the service calls [notifyTurnOff] when
 * the user taps Turn off in its notification.
 */
class ComputerChannel(private val context: Context) : MethodChannel.MethodCallHandler {

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL)
        channel?.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "start" -> {
                    context.startForegroundService(serviceIntent(call))
                    result.success(true)
                }
                "update" -> {
                    context.startService(serviceIntent(call))
                    result.success(true)
                }
                "stop" -> {
                    context.stopService(Intent(context, ComputerLinkService::class.java))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            // Android can refuse a foreground service start, for example
            // while the app is not visible. Dart turns the link off.
            result.error("computer_service_failed", e.message, null)
        }
    }

    private fun serviceIntent(call: MethodCall): Intent =
        ComputerLinkService.intent(
            context = context,
            address = call.argument<String>("address"),
            open = call.argument<Boolean>("open") ?: false,
            computer = call.argument<String>("computer"),
        )

    companion object {
        const val CHANNEL = "com.skltn.aurora/computer_service"
        private var channel: MethodChannel? = null

        /** Tells Dart that the notification's Turn off was pressed. */
        fun notifyTurnOff() {
            try {
                channel?.invokeMethod("turnOff", null)
            } catch (_: Exception) {
                // The Flutter side may be gone; the service still stops.
            }
        }
    }
}
