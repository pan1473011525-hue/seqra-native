package com.seqra.mobile.ui.components

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.Alignment
import com.seqra.mobile.ui.theme.SeqraSpacing

/**
 * Seqra standard top bar.
 *
 * - Height: 56dp (Material3 default)
 * - Background: surface
 * - No elevation (flat)
 *
 * Usage:
 *   SeqraTopBar(title = "设置")
 *   SeqraTopBar(title = "今日任务", onBack = { navController.popBackStack() })
 *   SeqraTopBar(title = "编辑", onBack = { ... }, actions = { IconButton(...) { ... } })
 */
@Composable
fun SeqraTopBar(
    title: String,
    onBack: (() -> Unit)? = null,
    actions: @Composable (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier.fillMaxWidth().padding(horizontal = SeqraSpacing.md, vertical = SeqraSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (onBack != null) SeqraCircleIconButton(Icons.AutoMirrored.Filled.ArrowBack, "返回", onBack)
        Text(title, modifier = Modifier.weight(1f).padding(horizontal = SeqraSpacing.sm), style = MaterialTheme.typography.titleLarge)
        if (actions != null) actions()
    }
}
