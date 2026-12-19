package app.ruqiclass.carp

import android.util.Base64
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/** Local extraction resistance only: bootstrap material necessarily ships in APK. */
internal object AiBuiltInCredentials {
    private val bindings = mapOf(
        "sol" to "https://ai-pixel.online",
        "deepseek" to "https://discovery-api.intern-ai.org.cn/v1",
        "asr" to "wss://ws-bnoc42o2aesi4iao.cn-beijing.maas.aliyuncs.com/api-ws/v1/inference"
    )

    fun read(): Map<String, String> = bindings.filterKeys { it != "asr" }.mapValues { (id, endpoint) -> readOne(id, endpoint) }

    fun voiceKey(): String = readOne("asr", bindings.getValue("asr"))

    private fun readOne(id: String, endpoint: String): String {
        val payload = AiEmbeddedPayload.get(id)
        return if (payload == null) "" else {
            val left = Base64.decode(payload[0], Base64.NO_WRAP)
            val right = Base64.decode(payload[1], Base64.NO_WRAP)
            val bytes = Base64.decode(payload[2], Base64.NO_WRAP)
            require(left.size == 32 && right.size == 32 && bytes.size >= 28)
            val secret = ByteArray(32) { i -> (left[i].toInt() xor right[i].toInt()).toByte() }
            try {
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(secret, "AES"),
                    GCMParameterSpec(128, bytes.copyOfRange(0, 12)))
                cipher.updateAAD("app.ruqiclass.carp/shared:$id:$endpoint".toByteArray(Charsets.UTF_8))
                val plain = cipher.doFinal(bytes.copyOfRange(12, bytes.size))
                try {
                    val value = plain.toString(Charsets.UTF_8)
                    require(value.isNotEmpty() && value.length <= 4096 && value.none { it.isWhitespace() })
                    value
                } finally { plain.fill(0) }
            } finally { secret.fill(0); left.fill(0); right.fill(0) }
        }
    }
}
