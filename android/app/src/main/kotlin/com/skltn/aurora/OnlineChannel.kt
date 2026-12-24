package com.skltn.aurora

import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Aurora online's native half on `com.skltn.aurora/online`.
 *
 * PBKDF2-HMAC-SHA256 is computed here over javax.crypto.Mac with the UTF-8
 * passphrase bytes as the key, on one background thread, and answered on the
 * main thread. A passphrase, salt or key is never logged or put in an error.
 * The phone's model is also answered here for the device list.
 */
class OnlineChannel : MethodChannel.MethodCallHandler {

    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "deviceName" -> result.success(deviceName())
            "deriveKey" -> deriveKey(call, result)
            else -> result.notImplemented()
        }
    }

    private fun deviceName(): String? {
        val model = try {
            Build.MODEL?.trim()
        } catch (_: Exception) {
            null
        }
        return if (model.isNullOrEmpty()) null else model
    }

    private fun deriveKey(call: MethodCall, result: MethodChannel.Result) {
        val passphrase = call.argument<ByteArray>("passphrase")
        val salt = call.argument<ByteArray>("salt")
        val rounds = call.argument<Int>("rounds")
        if (passphrase == null || salt == null || rounds == null || rounds < 1) {
            result.error("bad_request", "bad_request", null)
            return
        }
        executor.execute {
            val answer = runCatching { pbkdf2(passphrase, salt, rounds) }
            main.post {
                answer.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { result.error("derive_failed", "derive_failed", null) },
                )
            }
        }
    }

    /** PBKDF2-HMAC-SHA256, one block of 32 bytes, with no allocation in the round loop. */
    private fun pbkdf2(password: ByteArray, salt: ByteArray, rounds: Int): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(password, "HmacSHA256"))

        val block = ByteArray(salt.size + 4)
        System.arraycopy(salt, 0, block, 0, salt.size)
        block[salt.size] = 0
        block[salt.size + 1] = 0
        block[salt.size + 2] = 0
        block[salt.size + 3] = 1

        val u = ByteArray(32)
        val t = ByteArray(32)

        mac.update(block)
        mac.doFinal(u, 0)
        System.arraycopy(u, 0, t, 0, 32)

        var round = 1
        while (round < rounds) {
            mac.update(u)
            mac.doFinal(u, 0)
            var i = 0
            while (i < 32) {
                t[i] = (t[i].toInt() xor u[i].toInt()).toByte()
                i++
            }
            round++
        }
        return t
    }

    companion object {
        private const val CHANNEL = "com.skltn.aurora/online"
    }
}
