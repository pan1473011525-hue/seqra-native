package com.seqra.mobile.ui.theme

import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private val SeqraLightColors: ColorScheme = lightColorScheme(
    primary = Color(0xFF3F7AF2),
    onPrimary = Color.White,
    secondary = Color(0xFF637D7D),
    tertiary = Color(0xFF8F63DB),
    background = Color(0xFFF2F8F5),
    surface = Color(0xFFFFFFFF),
    surfaceVariant = Color(0xFFF7FAFA),
    onBackground = Color(0xFF212B2E),
    onSurface = Color(0xFF212B2E),
    outline = Color(0xFFD2D8DC),
)

private val SeqraDarkColors: ColorScheme = darkColorScheme(
    primary = Color(0xFF65D4C9),
    onPrimary = Color(0xFF063C37),
    secondary = Color(0xFFAAB8B4),
    tertiary = Color(0xFFC6B8F4),
    background = Color(0xFF101715),
    surface = Color(0xFF17201E),
    surfaceVariant = Color(0xFF22302D),
    onBackground = Color(0xFFE8F1EE),
    onSurface = Color(0xFFE8F1EE),
    outline = Color(0xFF3B504C),
)

@Immutable
enum class ThemeMode(val storageValue: String, val label: String) {
    SYSTEM("system", "跟随系统"),
    LIGHT("light", "浅色"),
    DARK("dark", "深色");

    companion object {
        fun fromStorage(value: String?): ThemeMode = entries.firstOrNull { it.storageValue == value } ?: SYSTEM
    }
}

fun ThemeMode.usesDarkPalette(systemIsDark: Boolean): Boolean = when (this) {
    ThemeMode.SYSTEM -> systemIsDark
    ThemeMode.LIGHT -> false
    ThemeMode.DARK -> true
}

object SeqraSelectionTokens {
    const val selectedSurfaceAlpha = .18f
    const val selectedPressedSurfaceAlpha = .26f
    const val selectedBorderAlpha = .62f
    const val pressedScale = .98f
    const val disabledAlpha = .46f
}

@Immutable
data class SeqraThemeTokens(
    val background: Color,
    val surface: Color,
    val glass: Color,
    val border: Color,
    val primaryText: Color,
    val secondaryText: Color,
    val divider: Color,
)

val LocalSeqraThemeTokens = staticCompositionLocalOf {
    SeqraThemeTokens(
        background = Color(0xFFF2F8F5),
        surface = Color.White,
        glass = Color.White.copy(alpha = .72f),
        border = Color(0xFFD2D8DC).copy(alpha = .28f),
        primaryText = Color(0xFF212B2E),
        secondaryText = Color(0xFF637D7D),
        divider = Color(0xFFD2D8DC).copy(alpha = .14f),
    )
}

private fun themeTokens(colors: ColorScheme) = SeqraThemeTokens(
    background = colors.background,
    surface = colors.surface,
    glass = colors.surface.copy(alpha = .72f),
    border = colors.outline.copy(alpha = .28f),
    primaryText = colors.onSurface,
    secondaryText = colors.secondary,
    divider = colors.outline.copy(alpha = .14f),
)

object SeqraColors {
    val success = Color(0xFF47A672)
    val warning = Color(0xFFF2992E)
    val danger = Color(0xFFB8332B)
    val info = Color(0xFF637D7D)
    val cardTint = Color(0xFFF7FAFA)
    val noteTint = Color(0xFFFFF7D7)
    val tertiaryText = Color(0xFF788F8F)
    val controlSurface = Color(0xFFF7FAFA)
    val tabInactive = Color(0xFF6D7F82)
    val tabStroke = Color(0xFFD7E2E2)
}

object SeqraSpacing {
    val xxs: Dp = 4.dp
    val xs: Dp = 8.dp
    val sm: Dp = 12.dp
    val md: Dp = 16.dp
    val lg: Dp = 20.dp
    val xl: Dp = 24.dp
}

object SeqraRadius {
    val sm: Dp = 8.dp
    val md: Dp = 14.dp
    val lg: Dp = 16.dp
    val pill: Dp = 999.dp
}

val SeqraTypography = Typography(
    headlineMedium = Typography().headlineMedium.copy(fontSize = 22.sp, fontWeight = FontWeight.Bold),
    titleLarge = Typography().titleLarge.copy(fontSize = 22.sp, fontWeight = FontWeight.Bold),
    titleMedium = Typography().titleMedium.copy(fontSize = 17.sp, fontWeight = FontWeight.SemiBold),
    titleSmall = Typography().titleSmall.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold),
    bodyLarge = Typography().bodyLarge.copy(fontSize = 15.sp),
    bodyMedium = Typography().bodyMedium.copy(fontSize = 14.sp),
    bodySmall = Typography().bodySmall.copy(fontSize = 12.sp),
    labelMedium = Typography().labelMedium.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold),
    labelSmall = Typography().labelSmall.copy(fontSize = 10.sp, fontWeight = FontWeight.Bold),
)

@Composable
fun SeqraTheme(themeMode: ThemeMode = ThemeMode.SYSTEM, content: @Composable () -> Unit) {
    val isDark = themeMode.usesDarkPalette(isSystemInDarkTheme())
    val colors = if (isDark) SeqraDarkColors else SeqraLightColors
    CompositionLocalProvider(LocalSeqraThemeTokens provides themeTokens(colors)) {
        MaterialTheme(
            colorScheme = colors,
            typography = SeqraTypography,
            shapes = Shapes(
                small = androidx.compose.foundation.shape.RoundedCornerShape(SeqraRadius.sm),
                medium = androidx.compose.foundation.shape.RoundedCornerShape(SeqraRadius.md),
                large = androidx.compose.foundation.shape.RoundedCornerShape(SeqraRadius.lg),
            ),
            content = content,
        )
    }
}
