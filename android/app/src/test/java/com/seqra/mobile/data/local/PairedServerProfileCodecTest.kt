package com.seqra.mobile.data.local

import com.seqra.mobile.data.model.PairedServerProfile
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PairedServerProfileCodecTest {
    private val profile = PairedServerProfile("server-a", "http://192.168.1.93:3100", "工作室电脑", "instance-a", createdAt = "2026-07-13T00:00:00Z")

    @Test fun profileRoundTrips() = assertEquals(profile, PairedServerProfileCodec.decode(PairedServerProfileCodec.encode(listOf(profile))).single())
    @Test fun emptyProfilesRoundTrip() = assertTrue(PairedServerProfileCodec.decode(PairedServerProfileCodec.encode(emptyList())).isEmpty())
    @Test fun malformedProfilesRecoverEmpty() = assertTrue(PairedServerProfileCodec.decode("not-json").isEmpty())
    @Test fun profileOrderIsPreserved() {
        val profiles = listOf(profile, profile.copy(id = "server-b", serverUrl = "http://studio.local:3100"))
        assertEquals(listOf("server-a", "server-b"), PairedServerProfileCodec.decode(PairedServerProfileCodec.encode(profiles)).map { it.id })
    }
    @Test fun optionalFieldsMayBeMissing() {
        val decoded = PairedServerProfileCodec.decode("[{\"id\":\"a\",\"serverUrl\":\"http://studio.local:3100\",\"createdAt\":\"now\"}]").single()
        assertEquals("a", decoded.id)
        assertEquals(null, decoded.instanceId)
    }
}
