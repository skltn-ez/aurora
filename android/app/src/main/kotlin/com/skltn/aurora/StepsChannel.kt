package com.skltn.aurora

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock
import androidx.core.app.ActivityCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * The native half of step counting, on the `com.skltn.aurora/steps`
 * channel. Reads Sensor.TYPE_STEP_COUNTER and the ACTIVITY_RECOGNITION
 * permission state. A phone without the sensor is normal: hasSensor just
 * returns false. The permission is requested from Dart with permission_handler,
 * never from here: an Activity result is not delivered to a plugin.
 */
class StepsChannel(private val context: Context) : MethodChannel.MethodCallHandler {

    private val executor = Executors.newSingleThreadExecutor()
    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        executor.execute {
            val out = runCatching { handle(call) }
            main.post {
                out.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { result.error("steps_failed", it.message, null) },
                )
            }
        }
    }

    private fun handle(call: MethodCall): Any? = when (call.method) {
        "hasSensor" -> sensorManager()?.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null
        "permissionState" -> permissionState()
        "readCounter" -> readCounter()
        else -> throw UnsupportedOperationException(call.method)
    }

    private fun sensorManager() =
        context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager

    private fun permissionState(): String {
        if (Build.VERSION.SDK_INT < 29) return "granted"
        return if (
            ActivityCompat.checkSelfPermission(context, Manifest.permission.ACTIVITY_RECOGNITION) ==
            PackageManager.PERMISSION_GRANTED
        ) "granted" else "denied"
    }

    /**
     * One reading of the counter. TYPE_STEP_COUNTER keeps its last value,
     * so a short-lived listener is enough: the first event arrives at
     * once. Times out to "unavailable" when the sensor never answers.
     */
    private fun readCounter(): Map<String, Any?> {
        val sm = sensorManager()
        val sensor = sm?.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
        if (sm == null || sensor == null) {
            return mapOf("available" to false)
        }
        val latch = CountDownLatch(1)
        var count: Float? = null
        val listener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                count = event.values.firstOrNull()
                latch.countDown()
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }
        sm.registerListener(
            listener,
            sensor,
            SensorManager.SENSOR_DELAY_NORMAL,
            main,
        )
        try {
            latch.await(LATCH_MS, TimeUnit.MILLISECONDS)
        } finally {
            sm.unregisterListener(listener)
        }
        val elapsed = SystemClock.elapsedRealtime()
        return if (count == null) {
            mapOf("available" to false)
        } else {
            mapOf(
                "available" to true,
                "countSinceBoot" to count!!.toLong(),
                "elapsedRealtimeMs" to elapsed,
                "bootTimeUtcMs" to (System.currentTimeMillis() - elapsed),
            )
        }
    }

    companion object {
        const val CHANNEL = "com.skltn.aurora/steps"
        private const val LATCH_MS = 2500L
    }
}
