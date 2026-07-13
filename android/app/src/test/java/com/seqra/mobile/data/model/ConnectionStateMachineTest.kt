package com.seqra.mobile.data.model

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ConnectionStateMachineTest {
    @Test
    fun configuredUrlDoesNotMeanConnected() {
        assertEquals(ConnectionState.IDLE, ConnectionStateMachine.configured("http://server:3100", 1).state)
    }

    @Test
    fun healthSuccessMovesCheckingToConnected() {
        val checking = ConnectionStateMachine.beginCheck(
            ConnectionStateMachine.configured("http://server:3100", 1),
            "http://server:3100",
            1,
        )!!
        assertEquals(ConnectionState.CONNECTED, ConnectionStateMachine.healthSucceeded(checking, "http://server:3100", 1)?.state)
    }

    @Test
    fun networkFailureMovesCheckingToDisconnected() {
        val checking = checking()
        assertEquals(
            ConnectionState.DISCONNECTED,
            ConnectionStateMachine.healthFailed(checking, URL, GENERATION, ConnectionFailureKind.NETWORK)?.state,
        )
    }

    @Test
    fun protocolFailureMovesCheckingToError() {
        assertEquals(
            ConnectionState.ERROR,
            ConnectionStateMachine.healthFailed(checking(), URL, GENERATION, ConnectionFailureKind.PROTOCOL)?.state,
        )
    }

    @Test
    fun staleHealthResultCannotUpdateNewServer() {
        assertNull(ConnectionStateMachine.healthSucceeded(checking(), URL, GENERATION + 1))
    }

    @Test
    fun pullSuccessMovesConnectionToConnected() {
        assertEquals(
            ConnectionState.CONNECTED,
            ConnectionStateMachine.syncSucceeded(checking(), URL, GENERATION)?.state,
        )
    }

    @Test
    fun pullNetworkFailureMovesConnectionToDisconnected() {
        assertEquals(
            ConnectionState.DISCONNECTED,
            ConnectionStateMachine.syncFailed(checking(), URL, GENERATION, ConnectionFailureKind.NETWORK)?.state,
        )
    }

    @Test
    fun startupWithSavedUrlIsNotConnected() {
        val snapshot = ConnectionStateMachine.configured(URL, GENERATION)
        assertEquals(ConnectionState.IDLE, snapshot.state)
        assertEquals(false, snapshot.state == ConnectionState.CONNECTED)
    }

    private fun checking() = ConnectionStateMachine.beginCheck(
        ConnectionStateMachine.configured(URL, GENERATION),
        URL,
        GENERATION,
    )!!

    private companion object {
        const val URL = "http://server:3100"
        const val GENERATION = 1L
    }
}
