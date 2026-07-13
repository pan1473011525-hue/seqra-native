package com.seqra.mobile.ui.theme

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ThemeModeTest {
    @Test
    fun preferenceStorageRoundTripsEachThemeMode() {
        ThemeMode.entries.forEach { mode ->
            assertEquals(mode, ThemeMode.fromStorage(mode.storageValue))
        }
    }

    @Test
    fun malformedPreferenceFallsBackToSystem() {
        assertEquals(ThemeMode.SYSTEM, ThemeMode.fromStorage(null))
        assertEquals(ThemeMode.SYSTEM, ThemeMode.fromStorage("unknown"))
    }

    @Test
    fun systemThemeFollowsDeviceWhileExplicitModesStayStable() {
        assertTrue(ThemeMode.SYSTEM.usesDarkPalette(systemIsDark = true))
        assertFalse(ThemeMode.SYSTEM.usesDarkPalette(systemIsDark = false))
        assertTrue(ThemeMode.DARK.usesDarkPalette(systemIsDark = false))
        assertFalse(ThemeMode.LIGHT.usesDarkPalette(systemIsDark = true))
    }

    @Test
    fun selectedStateTokensRemainMoreProminentThanDefaultGlass() {
        assertTrue(SeqraSelectionTokens.selectedSurfaceAlpha > 0f)
        assertTrue(SeqraSelectionTokens.selectedBorderAlpha > SeqraSelectionTokens.selectedSurfaceAlpha)
        assertTrue(SeqraSelectionTokens.pressedScale < 1f)
        assertTrue(SeqraSelectionTokens.disabledAlpha < 1f)
    }
}
