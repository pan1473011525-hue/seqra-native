package com.seqra.mobile.data.model

data class PairedServerProfile(
    val id: String,
    val serverUrl: String,
    val displayName: String? = null,
    val instanceId: String? = null,
    val lastConnectedAt: String? = null,
    val lastUsedAt: String? = null,
    val createdAt: String,
)
