package com.seqra.mobile.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CloudDownload
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.QrCodeScanner
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.filled.DarkMode
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.text.style.TextOverflow
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraRadius

@Composable
fun SeqraSettingsSection(
    title: String,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(dimensions.itemSpacing / 2)) {
        Text(
            title,
            modifier = Modifier.padding(start = 4.dp, top = dimensions.itemSpacing),
            style = MaterialTheme.typography.titleMedium,
            color = SeqraColors.tertiaryText,
            fontWeight = FontWeight.Bold,
        )
        SeqraSurface(
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(dimensions.cardCornerRadius + 8.dp),
            shadow = .5.dp,
        ) {
            Column(content = content)
        }
    }
}

@Composable
fun SeqraSettingsDivider() {
    Box(
        Modifier
            .fillMaxWidth()
            .padding(start = 54.dp)
            .height(1.dp)
            .background(MaterialTheme.colorScheme.outline.copy(alpha = .14f)),
    )
}

@Composable
fun SeqraSettingsRow(
    icon: ImageVector,
    title: String,
    subtitle: String,
    actionTitle: String? = null,
    enabled: Boolean = true,
    primary: Boolean = false,
    onAction: (() -> Unit)? = null,
    selected: Boolean = false,
) {
    val dimensions = LocalSeqraResponsiveDimensions.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 72.dp)
            .clip(RoundedCornerShape(SeqraRadius.md))
            .background(if (selected) MaterialTheme.colorScheme.primary.copy(alpha = .08f) else Color.Transparent)
            .padding(horizontal = dimensions.cardPadding, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(dimensions.itemSpacing),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .size(42.dp)
                .clip(CircleShape)
                .background(rowTint(icon).copy(alpha = 0.13f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = title, tint = rowTint(icon), modifier = Modifier.size(22.dp))
        }
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(subtitle, color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        if (actionTitle != null && onAction != null) {
            SeqraCapsuleButton(
                actionTitle,
                onAction,
                enabled = enabled,
                selected = primary,
                compact = true,
                accentColor = rowTint(icon),
                fillVisualWidth = true,
                modifier = Modifier.width(104.dp),
            )
        }
    }
}

@Composable
fun SeqraStatusPill(text: String, color: Color, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(999.dp))
            .background(color.copy(alpha = .11f))
            .border(1.dp, color.copy(alpha = .18f), RoundedCornerShape(999.dp))
            .padding(horizontal = 9.dp, vertical = 5.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(6.dp).clip(RoundedCornerShape(999.dp)).background(color))
        Text(text, color = color, style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.SemiBold, maxLines = 1)
    }
}

@Composable
fun SeqraComputerGlyph(modifier: Modifier = Modifier, color: Color = MaterialTheme.colorScheme.primary, contentDescription: String = "电脑") {
    androidx.compose.foundation.Canvas(
        modifier = modifier.semantics { this.contentDescription = contentDescription },
    ) {
        val stroke = Stroke(width = size.minDimension * .075f, cap = StrokeCap.Round, join = StrokeJoin.Round)
        val left = size.width * .14f
        val top = size.height * .18f
        val right = size.width * .86f
        val bottom = size.height * .70f
        drawRoundRect(
            color = color,
            topLeft = androidx.compose.ui.geometry.Offset(left, top),
            size = androidx.compose.ui.geometry.Size(right - left, bottom - top),
            cornerRadius = CornerRadius(size.minDimension * .08f),
            style = stroke,
        )
        drawLine(color, androidx.compose.ui.geometry.Offset(size.width * .36f, size.height * .84f), androidx.compose.ui.geometry.Offset(size.width * .64f, size.height * .84f), strokeWidth = stroke.width, cap = StrokeCap.Round)
        drawLine(color, androidx.compose.ui.geometry.Offset(size.width * .50f, bottom), androidx.compose.ui.geometry.Offset(size.width * .50f, size.height * .84f), strokeWidth = stroke.width, cap = StrokeCap.Round)
    }
}

@Composable
private fun rowTint(icon: ImageVector): Color = when (icon) {
    Icons.Filled.CloudDownload -> MaterialTheme.colorScheme.primary
    Icons.Filled.CloudUpload -> SeqraColors.success
    Icons.Filled.QrCodeScanner -> MaterialTheme.colorScheme.tertiary
    Icons.Filled.Warning -> SeqraColors.warning
    Icons.Filled.Delete -> SeqraColors.danger
    Icons.Filled.Notifications -> SeqraColors.warning
    Icons.Filled.DarkMode -> MaterialTheme.colorScheme.primary
    else -> MaterialTheme.colorScheme.secondary
}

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
    SeqraSettingsRow(icon, title, subtitle, actionTitle, enabled, primary, onAction)
}
