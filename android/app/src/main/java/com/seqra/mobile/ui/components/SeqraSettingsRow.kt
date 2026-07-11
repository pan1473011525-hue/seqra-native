package com.seqra.mobile.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.seqra.mobile.ui.theme.SeqraSpacing

@Composable
fun SettingsActionRow(
    icon: ImageVector,
    title: String,
    subtitle: String,
    actionTitle: String? = null,
    enabled: Boolean = true,
    primary: Boolean = false,
    onAction: (() -> Unit)? = null,
) {
    SeqraPanel {
        Row(
            horizontalArrangement = Arrangement.spacedBy(SeqraSpacing.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = MaterialTheme.typography.titleSmall)
                Text(subtitle, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodyMedium)
            }
            if (actionTitle != null && onAction != null) {
                if (primary) {
                    Button(onClick = onAction, enabled = enabled) {
                        Text(actionTitle, fontWeight = FontWeight.SemiBold)
                    }
                } else {
                    OutlinedButton(onClick = onAction, enabled = enabled) {
                        Text(actionTitle, fontWeight = FontWeight.SemiBold)
                    }
                }
            }
        }
    }
}
