package com.seqra.mobile.data.discovery

enum class DiscoveryStatus {
    BLOCKED_SERVER_ADVERTISEMENT,
}

/**
 * The current desktop Server has no mDNS/NSD advertisement contract.
 * Keep discovery explicit and side-effect free until that contract exists.
 */
object SeqraServerDiscovery {
    val status: DiscoveryStatus = DiscoveryStatus.BLOCKED_SERVER_ADVERTISEMENT
}
