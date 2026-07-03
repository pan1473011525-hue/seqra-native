package com.seqra.mobile.ui.theme

import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private val SeqraLightColors: ColorScheme = lightColorScheme(
    primary = Color(0xFF167A72),
    onPrimary = Color.White,
    secondary = Color(0xFF5D6670),
    tertiary = Color(0xFF7A5CBA),
    background = Color(0xFFF7FAF8),
    surface = Color(0xFFFFFFFF),
    surfaceVariant = Color(0xFFE9F0ED),
    onBackground = Color(0xFF17201E),
    onSurface = Color(0xFF17201E),
    outline = Color(0xFFC9D7D2),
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

object SeqraColors {
    val success = Color(0xFF11845B)
    val warning = Color(0xFFB26A00)
    val danger = Color(0xFFD34A4A)
    val info = Color(0xFF2F6FA3)
    val cardTint = Color(0xFFF1F7F4)
    val noteTint = Color(0xFFFFF7D7)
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
    val sm: Dp = 10.dp
    val md: Dp = 16.dp
    val lg: Dp = 20.dp
    val pill: Dp = 999.dp
}

val SeqraTypography = Typography(
    titleLarge = Typography().titleLarge.copy(fontSize = 22.sp, fontWeight = FontWeight.SemiBold),
    titleMedium = Typography().titleMedium.copy(fontSize = 17.sp, fontWeight = FontWeight.SemiBold),
    titleSmall = Typography().titleSmall.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold),
    bodyMedium = Typography().bodyMedium.copy(fontSize = 14.sp),
    labelMedium = Typography().labelMedium.copy(fontSize = 12.sp, fontWeight = FontWeight.Medium),
)

@Composable
fun SeqraTheme(content: @Composable () -> Unit) {
    val colors = if (isSystemInDarkTheme()) SeqraDarkColors else SeqraLightColors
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
