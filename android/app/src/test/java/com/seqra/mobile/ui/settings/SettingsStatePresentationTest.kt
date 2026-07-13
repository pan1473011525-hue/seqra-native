package com.seqra.mobile.ui.settings

import com.seqra.mobile.data.local.PairingInfo
import com.seqra.mobile.data.model.ConnectionState
import com.seqra.mobile.data.model.PairedServerProfile
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.viewmodel.SyncUiState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SettingsStatePresentationTest {
    @Test fun unconfiguredLabelIsStable() = assertEquals("未配对", ConnectionState.UNCONFIGURED.label)
    @Test fun idleLabelIsStable() = assertEquals("未检测", ConnectionState.IDLE.label)
    @Test fun checkingLabelIsStable() = assertEquals("连接中…", ConnectionState.CHECKING.label)
    @Test fun connectedLabelIsStable() = assertEquals("已连接", ConnectionState.CONNECTED.label)
    @Test fun disconnectedLabelIsStable() = assertEquals("已断开", ConnectionState.DISCONNECTED.label)
    @Test fun errorLabelIsStable() = assertEquals("连接异常", ConnectionState.ERROR.label)
    @Test fun defaultStateIsUnpaired() = assertFalse(SyncUiState().isPaired)
    @Test fun serverUrlMakesStatePaired() = assertTrue(SyncUiState(pairing = PairingInfo(serverUrl = "http://lan:3100")).isPaired)
    @Test fun pendingTaskCountIsDerivedFromTasks() {
        assertEquals(2, SyncUiState(tasks = listOf(SeqraTask(title = "一", module = "模块"), SeqraTask(title = "二", module = "模块"))).pendingCount)
    }
    @Test fun activeProfileIdIsPresentedWithoutChangingProfileData() {
        val profile = PairedServerProfile("p1", "http://lan:3100", displayName = "办公电脑", createdAt = "now")
        val state = SyncUiState(pairedServerProfiles = listOf(profile), activeProfileId = profile.id)
        assertEquals(profile.id, state.activeProfileId)
        assertEquals("办公电脑", state.pairedServerProfiles.single().displayName)
    }
    @Test fun pendingDailyPlacementCountIsPreserved() = assertEquals(3, SyncUiState(pendingDailyPlacementCount = 3).pendingDailyPlacementCount)
    @Test fun failedDailyPlacementCountIsPreserved() = assertEquals(2, SyncUiState(failedDailyPlacementCount = 2).failedDailyPlacementCount)
    @Test fun connectionErrorTextIsPreserved() = assertEquals("无法连接", SyncUiState(lastError = "无法连接").lastError)
}
