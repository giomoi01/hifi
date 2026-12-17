package com.vn.hifi

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec

/**
 * Native PBKDF2-HMAC-SHA256 helper backed by a cached thread pool so key
 * derivation runs off the main thread and supports concurrent calls.
 */
class CryptoHelper {
    private val executor: ExecutorService = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())

    fun derivePbkdf2(
        password: String,
        salt: ByteArray,
        iterations: Int,
        keyLength: Int,
        result: MethodChannel.Result,
    ) {
        if (executor.isShutdown) {
            result.error("UNAVAILABLE", "Crypto helper is disposed.", null)
            return
        }
        if (iterations <= 0 || keyLength <= 0) {
            result.error("INVALID_ARGS", "Iterations and keyLength must be positive.", null)
            return
        }
        executor.execute {
            val spec = PBEKeySpec(password.toCharArray(), salt, iterations, keyLength * 8)
            try {
                val factory = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
                val derived = factory.generateSecret(spec).encoded
                mainHandler.post { result.success(derived) }
            } catch (e: Exception) {
                mainHandler.post { result.error("PBKDF2_ERROR", e.message, null) }
            } finally {
                spec.clearPassword()
            }
        }
    }

    fun dispose() {
        executor.shutdownNow()
    }
}
