package com.seqra.mobile.ui.theme

import androidx.compose.ui.graphics.Color

enum class SeqraColorPreset(
    val key: String,
    val displayName: String,
    val accent: Color,
    val background: Color,
    val border: Color,
) {
    SAGE(
        key = "sage",
        displayName = "月雾青",
        accent = Color(red = 0.47f, green = 0.78f, blue = 0.63f),
        background = Color(red = 0.91f, green = 0.98f, blue = 0.95f),
        border = Color(red = 0.47f, green = 0.78f, blue = 0.63f).copy(alpha = 0.42f),
    ),
    SKY(
        key = "sky",
        displayName = "冷湖蓝",
        accent = Color(red = 0.44f, green = 0.72f, blue = 0.87f),
        background = Color(red = 0.90f, green = 0.97f, blue = 1.00f),
        border = Color(red = 0.44f, green = 0.72f, blue = 0.87f).copy(alpha = 0.42f),
    ),
    LAVENDER(
        key = "lavender",
        displayName = "薄藤紫",
        accent = Color(red = 0.66f, green = 0.60f, blue = 0.91f),
        background = Color(red = 0.95f, green = 0.93f, blue = 1.00f),
        border = Color(red = 0.66f, green = 0.60f, blue = 0.91f).copy(alpha = 0.42f),
    ),
    WHEAT(
        key = "wheat",
        displayName = "烛金琥珀",
        accent = Color(red = 0.88f, green = 0.68f, blue = 0.44f),
        background = Color(red = 1.00f, green = 0.96f, blue = 0.88f),
        border = Color(red = 0.88f, green = 0.68f, blue = 0.44f).copy(alpha = 0.42f),
    ),
    PEACH(
        key = "peach",
        displayName = "樱雾粉",
        accent = Color(red = 0.87f, green = 0.56f, blue = 0.64f),
        background = Color(red = 1.00f, green = 0.92f, blue = 0.95f),
        border = Color(red = 0.87f, green = 0.56f, blue = 0.64f).copy(alpha = 0.42f),
    ),
    PAPER(
        key = "paper",
        displayName = "雾钢蓝",
        accent = Color(red = 0.56f, green = 0.63f, blue = 0.71f),
        background = Color(red = 0.93f, green = 0.96f, blue = 0.98f),
        border = Color(red = 0.56f, green = 0.63f, blue = 0.71f).copy(alpha = 0.42f),
    );
}

object ColorPresetMapper {
    val presets: List<SeqraColorPreset> = listOf(
        SeqraColorPreset.SAGE,
        SeqraColorPreset.SKY,
        SeqraColorPreset.LAVENDER,
        SeqraColorPreset.WHEAT,
        SeqraColorPreset.PEACH,
        SeqraColorPreset.PAPER,
    )

    fun fromKey(rawKey: String?): SeqraColorPreset {
        val normalized = rawKey.orEmpty().trim()
        return when (normalized) {
            "sage", "green", "mint" -> SeqraColorPreset.SAGE
            "sky", "blue", "mistBlue" -> SeqraColorPreset.SKY
            "lavender", "purple" -> SeqraColorPreset.LAVENDER
            "wheat", "orange", "amber" -> SeqraColorPreset.WHEAT
            "peach", "red", "rose" -> SeqraColorPreset.PEACH
            "paper" -> SeqraColorPreset.PAPER
            else -> SeqraColorPreset.PAPER
        }
    }

    fun canonicalKey(rawKey: String?): String = fromKey(rawKey).key
}
