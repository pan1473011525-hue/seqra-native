package com.seqra.mobile.data.model

import java.net.URI
import java.time.Instant

data class PairingPayload(
    val serverUrl: String,
    val pairingCode: String? = null,
    val expiresAt: Instant? = null,
    val serverName: String? = null,
)

enum class PairingValidationError {
    EMPTY,
    PAYLOAD_TOO_LONG,
    MALFORMED_JSON,
    NOT_SEQRA_PAYLOAD,
    UNSUPPORTED_VERSION,
    MISSING_SERVER,
    INVALID_SERVER_URL,
    INVALID_PAIRING_CODE,
    EXPIRED,
}

data class PairingValidationResult(
    val payload: PairingPayload? = null,
    val error: PairingValidationError? = null,
) {
    val isValid: Boolean get() = payload != null && error == null
}

object PairingPayloadParser {
    private const val MAX_PAYLOAD_BYTES = 4_096

    fun parseQr(raw: String): PairingValidationResult {
        val trimmed = raw.trim()
        if (trimmed.isBlank()) return PairingValidationResult(error = PairingValidationError.EMPTY)
        if (trimmed.toByteArray(Charsets.UTF_8).size > MAX_PAYLOAD_BYTES) {
            return PairingValidationResult(error = PairingValidationError.PAYLOAD_TOO_LONG)
        }
        if (listOf("app", "server", "pairingCode", "expiresAt", "type", "version").any { key ->
                Regex("\\\"$key\\\"\\s*:").findAll(trimmed).count() > 1
            }) {
            return PairingValidationResult(error = PairingValidationError.MALFORMED_JSON)
        }
        val json = runCatching { org.json.JSONObject(trimmed) }.getOrElse {
            return PairingValidationResult(error = PairingValidationError.MALFORMED_JSON)
        }
        if (json.optString("app") != "Seqra") {
            return PairingValidationResult(error = PairingValidationError.NOT_SEQRA_PAYLOAD)
        }
        if (json.has("type") && json.optString("type") != "seqra-pairing") {
            return PairingValidationResult(error = PairingValidationError.NOT_SEQRA_PAYLOAD)
        }
        if (json.has("version") && json.optInt("version", -1) != 1) {
            return PairingValidationResult(error = PairingValidationError.UNSUPPORTED_VERSION)
        }
        val server = json.optString("server").ifBlank {
            return PairingValidationResult(error = PairingValidationError.MISSING_SERVER)
        }
        val urlError = validateServerUrl(server)
        if (urlError != null) return PairingValidationResult(error = urlError)
        val code = json.optString("pairingCode").ifBlank {
            return PairingValidationResult(error = PairingValidationError.INVALID_PAIRING_CODE)
        }
        if (!code.matches(Regex("\\d{6}"))) {
            return PairingValidationResult(error = PairingValidationError.INVALID_PAIRING_CODE)
        }
        val expiresAt = json.optString("expiresAt").ifBlank { null }?.let { value ->
            runCatching { Instant.parse(value) }.getOrElse {
                return PairingValidationResult(error = PairingValidationError.EXPIRED)
            }
        }
        if (expiresAt != null && !expiresAt.isAfter(Instant.now())) {
            return PairingValidationResult(error = PairingValidationError.EXPIRED)
        }
        return PairingValidationResult(
            payload = PairingPayload(
                serverUrl = normalizeServerUrl(server),
                pairingCode = code,
                expiresAt = expiresAt,
                serverName = json.optString("serverName").ifBlank { null },
            ),
        )
    }

    fun parseManual(raw: String): PairingValidationResult {
        val value = raw.trim()
        if (value.isBlank()) return PairingValidationResult(error = PairingValidationError.EMPTY)
        val normalized = if (value.startsWith("http://", true) || value.startsWith("https://", true)) value else "http://$value"
        val error = validateServerUrl(normalized)
        return if (error != null) PairingValidationResult(error = error)
        else PairingValidationResult(payload = PairingPayload(normalizeServerUrl(normalized)))
    }

    private fun validateServerUrl(raw: String): PairingValidationError? {
        val uri = runCatching { URI(raw.trim()) }.getOrNull() ?: return PairingValidationError.INVALID_SERVER_URL
        val scheme = uri.scheme?.lowercase()
        val host = uri.host?.trim().orEmpty()
        val port = uri.port
        if (scheme !in setOf("http", "https") || host.isBlank() || uri.userInfo != null || uri.fragment != null || uri.query != null) {
            return PairingValidationError.INVALID_SERVER_URL
        }
        if (port != -1 && port !in 1..65535) return PairingValidationError.INVALID_SERVER_URL
        if (host.equals("localhost", true) || host == "127.0.0.1" || host == "0.0.0.0" || host == "::1") {
            return PairingValidationError.INVALID_SERVER_URL
        }
        return null
    }

    private fun normalizeServerUrl(raw: String): String = raw.trim().trimEnd('/')
}
