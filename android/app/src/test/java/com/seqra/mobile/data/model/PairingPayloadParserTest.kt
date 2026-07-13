package com.seqra.mobile.data.model

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

class PairingPayloadParserTest {
    private val future = Instant.now().plusSeconds(120).toString()

    @Test fun validJson() = assertTrue(parse("http://192.168.1.93:3100").isValid)
    @Test fun validManualHostname() = assertTrue(PairingPayloadParser.parseManual("studio.local:3100").isValid)
    @Test fun wrongTypeRejected() = assertEquals(PairingValidationError.NOT_SEQRA_PAYLOAD, PairingPayloadParser.parseQr("{\"app\":\"Other\"}").error)
    @Test fun unsupportedVersionRejected() = assertEquals(PairingValidationError.UNSUPPORTED_VERSION, PairingPayloadParser.parseQr("{\"app\":\"Seqra\",\"version\":2}").error)
    @Test fun missingHostRejected() = assertEquals(PairingValidationError.INVALID_SERVER_URL, PairingPayloadParser.parseManual("http://:3100").error)
    @Test fun invalidPortRejected() = assertEquals(PairingValidationError.INVALID_SERVER_URL, PairingPayloadParser.parseManual("192.168.1.93:99999").error)
    @Test fun invalidSchemeRejected() = assertEquals(PairingValidationError.INVALID_SERVER_URL, PairingPayloadParser.parseManual("javascript:alert(1)").error)
    @Test fun credentialsRejected() = assertEquals(PairingValidationError.INVALID_SERVER_URL, PairingPayloadParser.parseManual("http://user:pass@192.168.1.93:3100").error)
    @Test fun tooLongRejected() = assertEquals(PairingValidationError.PAYLOAD_TOO_LONG, PairingPayloadParser.parseQr("x".repeat(4097)).error)
    @Test fun malformedRejected() = assertEquals(PairingValidationError.MALFORMED_JSON, PairingPayloadParser.parseQr("not-json").error)
    @Test fun ipv4Accepted() = assertTrue(parse("http://192.168.1.93:3100").isValid)
    @Test fun hostnameAccepted() = assertTrue(parse("http://studio.local:3100").isValid)
    @Test fun ipv6Accepted() = assertTrue(parse("http://[fe80::1]:3100").isValid)
    @Test fun whitespaceNormalized() = assertEquals("http://192.168.1.93:3100", parse("  http://192.168.1.93:3100/  ").payload?.serverUrl)
    @Test fun duplicateJsonFieldsDoNotBypassValidation() = assertEquals(PairingValidationError.MALFORMED_JSON, PairingPayloadParser.parseQr("{\"app\":\"Seqra\",\"server\":\"http://192.168.1.93:3100\",\"pairingCode\":\"1\",\"pairingCode\":\"x\"}").error)
    @Test fun expiredQrRejected() = assertEquals(PairingValidationError.EXPIRED, PairingPayloadParser.parseQr("{\"app\":\"Seqra\",\"server\":\"http://192.168.1.93:3100\",\"pairingCode\":\"123456\",\"expiresAt\":\"2020-01-01T00:00:00Z\"}").error)
    @Test fun localhostRejected() = assertEquals(PairingValidationError.INVALID_SERVER_URL, PairingPayloadParser.parseManual("localhost:3100").error)

    private fun parse(server: String) = PairingPayloadParser.parseQr(
        "{\"app\":\"Seqra\",\"server\":\"$server\",\"pairingCode\":\"123456\",\"expiresAt\":\"$future\"}",
    )
}
