package com.seqra.mobile.data.model

enum class ConnectionState(val label: String) {
    UNCONFIGURED("未配对"),
    IDLE("未检测"),
    CHECKING("连接中…"),
    CONNECTED("已连接"),
    DISCONNECTED("已断开"),
    ERROR("连接异常"),
}

enum class SyncState {
    IDLE,
    PULLING,
    PUSHING,
    SUCCESS,
    FAILED,
}

enum class ConnectionFailureKind {
    NETWORK,
    PROTOCOL,
}

fun connectionStateAfterFailure(kind: ConnectionFailureKind): ConnectionState =
    when (kind) {
        ConnectionFailureKind.NETWORK -> ConnectionState.DISCONNECTED
        ConnectionFailureKind.PROTOCOL -> ConnectionState.ERROR
    }

data class ConnectionSnapshot(
    val serverUrl: String = "",
    val generation: Long = 0L,
    val state: ConnectionState = ConnectionState.UNCONFIGURED,
)

object ConnectionStateMachine {
    fun configured(serverUrl: String, generation: Long): ConnectionSnapshot =
        if (serverUrl.isBlank()) {
            ConnectionSnapshot(generation = generation)
        } else {
            ConnectionSnapshot(serverUrl = serverUrl, generation = generation, state = ConnectionState.IDLE)
        }

    fun beginCheck(current: ConnectionSnapshot, serverUrl: String, generation: Long): ConnectionSnapshot? =
        current.takeIf { it.serverUrl == serverUrl && it.generation == generation }
            ?.copy(state = ConnectionState.CHECKING)

    fun healthSucceeded(current: ConnectionSnapshot, serverUrl: String, generation: Long): ConnectionSnapshot? =
        current.takeIf { it.serverUrl == serverUrl && it.generation == generation }
            ?.copy(state = ConnectionState.CONNECTED)

    fun healthFailed(
        current: ConnectionSnapshot,
        serverUrl: String,
        generation: Long,
        kind: ConnectionFailureKind,
    ): ConnectionSnapshot? =
        current.takeIf { it.serverUrl == serverUrl && it.generation == generation }
            ?.copy(state = connectionStateAfterFailure(kind))

    fun syncSucceeded(current: ConnectionSnapshot, serverUrl: String, generation: Long): ConnectionSnapshot? =
        healthSucceeded(current, serverUrl, generation)

    fun syncFailed(
        current: ConnectionSnapshot,
        serverUrl: String,
        generation: Long,
        kind: ConnectionFailureKind,
    ): ConnectionSnapshot? = healthFailed(current, serverUrl, generation, kind)
}
