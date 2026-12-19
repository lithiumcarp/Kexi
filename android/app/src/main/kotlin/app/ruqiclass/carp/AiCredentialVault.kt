package app.ruqiclass.carp

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.JsonReader
import android.util.JsonToken
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.StringReader
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.atomic.AtomicBoolean
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** One encrypted configuration record; all disk and crypto work stays on [worker]. */
class AiCredentialVault(context: Context) : AutoCloseable {
    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val closed = AtomicBoolean(false)

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method !in setOf("read", "write", "clear", "builtIns", "voiceKey")) {
            mainHandler.post { result.notImplemented() }
            return
        }
        if (closed.get()) {
            fail(result)
            return
        }
        try {
            worker.execute {
                try {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
                        throw GeneralSecurityException()
                    }
                    val value = when (call.method) {
                        "builtIns" -> AiBuiltInCredentials.read()
                        "voiceKey" -> AiBuiltInCredentials.voiceKey()
                        "read" -> read()
                        "write" -> {
                            write(call.arguments as? String ?: throw IllegalArgumentException())
                            null
                        }
                        else -> {
                            clear()
                            null
                        }
                    }
                    mainHandler.post { result.success(value) }
                } catch (_: Exception) {
                    // Never return JSON, key material, provider diagnostics or exception details.
                    fail(result)
                }
            }
        } catch (_: RejectedExecutionException) {
            fail(result)
        }
    }

    private fun fail(result: MethodChannel.Result) {
        mainHandler.post {
            result.error("ai_secrets_failed", "无法读取或保存助手配置，请稍后重试。", null)
        }
    }

    private fun preferences() = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    private fun read(): String? {
        val encoded = preferences().getString(RECORD_NAME, null) ?: return null
        if (encoded.length > MAX_ENCODED_LENGTH) throw GeneralSecurityException()
        val envelope = Base64.decode(encoded, Base64.NO_WRAP)
        if (envelope.size < 1 + IV_BYTES + TAG_BYTES ||
            envelope.size > MAX_CONFIG_BYTES + 1 + IV_BYTES + TAG_BYTES ||
            envelope[0] != FORMAT_VERSION
        ) throw GeneralSecurityException()
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(
            Cipher.DECRYPT_MODE,
            key(createIfAbsent = false),
            GCMParameterSpec(TAG_BYTES * 8, envelope.copyOfRange(1, 1 + IV_BYTES))
        )
        cipher.updateAAD(ASSOCIATED_DATA.toByteArray(Charsets.UTF_8))
        val plaintext = cipher.doFinal(envelope.copyOfRange(1 + IV_BYTES, envelope.size))
        try {
            val config = plaintext.toString(Charsets.UTF_8)
            validate(config)
            return config
        } finally {
            plaintext.fill(0)
        }
    }

    private fun write(config: String) {
        validate(config)
        val plaintext = config.toByteArray(Charsets.UTF_8)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        try {
            // AndroidKeyStore supplies a fresh random IV for each encryption.
            cipher.init(Cipher.ENCRYPT_MODE, key(createIfAbsent = true))
            cipher.updateAAD(ASSOCIATED_DATA.toByteArray(Charsets.UTF_8))
            val iv = cipher.iv
            if (iv.size != IV_BYTES) throw GeneralSecurityException()
            val ciphertext = cipher.doFinal(plaintext)
            val envelope = byteArrayOf(FORMAT_VERSION) + iv + ciphertext
            val encoded = Base64.encodeToString(envelope, Base64.NO_WRAP)
            // A single synchronous commit atomically replaces only the encrypted record.
            if (!preferences().edit().putString(RECORD_NAME, encoded).commit()) {
                throw IOException()
            }
        } finally {
            plaintext.fill(0)
        }
    }

    private fun clear() {
        // Explicit deletion is the only recovery that removes a corrupt record.
        if (!preferences().edit().remove(RECORD_NAME).commit()) throw IOException()
        // Explicit reset also releases an invalid old Keystore entry, allowing
        // the next save to generate a working key on this installation.
        KeyStore.getInstance(KEYSTORE_PROVIDER).apply {
            load(null)
            if (containsAlias(KEY_ALIAS)) deleteEntry(KEY_ALIAS)
        }
    }

    private fun validate(config: String) {
        if (config.length > MAX_CONFIG_BYTES ||
            config.toByteArray(Charsets.UTF_8).size > MAX_CONFIG_BYTES
        ) throw IllegalArgumentException()
        JsonReader(StringReader(config)).use { parser ->
            parser.isLenient = false
            if (parser.peek() != JsonToken.BEGIN_OBJECT) throw IllegalArgumentException()
            parser.skipValue()
            if (parser.peek() != JsonToken.END_DOCUMENT) throw IllegalArgumentException()
        }
    }

    private fun key(createIfAbsent: Boolean): SecretKey {
        val keyStore = KeyStore.getInstance(KEYSTORE_PROVIDER).apply { load(null) }
        if (keyStore.containsAlias(KEY_ALIAS)) {
            return keyStore.getKey(KEY_ALIAS, null) as? SecretKey
                ?: throw GeneralSecurityException()
        }
        // A missing key on read must not silently replace the key for existing ciphertext.
        if (!createIfAbsent) throw GeneralSecurityException()
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE_PROVIDER)
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setKeySize(256)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build()
        )
        return generator.generateKey()
    }

    /** Completes queued writes and releases the worker when its owner is destroyed. */
    override fun close() {
        if (closed.compareAndSet(false, true)) worker.shutdown()
    }

    companion object {
        const val CHANNEL_NAME = "app.ruqiclass.carp/ai-secrets"
        private const val PREFS_NAME = "ruqiclass_ai_secrets"
        private const val RECORD_NAME = "encrypted_config"
        private const val KEY_ALIAS = "ruqiclass_ai_secrets_v1"
        private const val KEYSTORE_PROVIDER = "AndroidKeyStore"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val ASSOCIATED_DATA = "app.ruqiclass.carp/ai-secrets:v1"
        private const val MAX_CONFIG_BYTES = 16 * 1024
        private const val IV_BYTES = 12
        private const val TAG_BYTES = 16
        private const val FORMAT_VERSION: Byte = 1
        private const val MAX_ENCODED_LENGTH = ((MAX_CONFIG_BYTES + 1 + IV_BYTES + TAG_BYTES + 2) / 3) * 4
    }
}
