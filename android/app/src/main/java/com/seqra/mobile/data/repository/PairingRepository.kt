package com.seqra.mobile.data.repository

import com.seqra.mobile.data.local.PairingInfo
import com.seqra.mobile.data.local.SettingsDataStore
import com.seqra.mobile.data.remote.HealthResult
import com.seqra.mobile.data.remote.PairingVerificationResult
import com.seqra.mobile.data.remote.SeqraApiClient
import kotlinx.coroutines.flow.Flow

class PairingRepository(
    private val settingsDataStore: SettingsDataStore,
    private val apiClient: SeqraApiClient,
) {
    val pairingInfo: Flow<PairingInfo> = settingsDataStore.pairingInfo

    suspend fun saveServerUrl(value: String) {
        settingsDataStore.saveServerUrl(value)
    }

    suspend fun testConnection(serverUrl: String): HealthResult =
        apiClient.health(serverUrl)

    suspend fun verifyPairing(serverUrl: String, pairingCode: String, deviceName: String): PairingVerificationResult =
        apiClient.verifyPairing(serverUrl, pairingCode, deviceName)
}
