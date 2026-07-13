package com.seqra.mobile.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import com.seqra.mobile.ui.theme.SeqraRadius

@Composable
fun StatusPill(status: TaskStatus) {
    val color = statusColor(status)
    val dimensions = LocalSeqraResponsiveDimensions.current
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(SeqraRadius.pill))
            .background(color.copy(alpha = 0.11f))
            .heightIn(min = dimensions.capsuleVisualHeight)
            .padding(horizontal = dimensions.statusPillHorizontalPadding, vertical = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        androidx.compose.foundation.Canvas(
            modifier = Modifier.size(7.dp),
        ) {
            drawCircle(color = color)
        }
        Text(
            text = status.label,
            color = color,
            style = MaterialTheme.typography.labelSmall,
            fontWeight = FontWeight.Bold,
        )
    }
}

@Composable
private fun statusColor(status: TaskStatus) = when (status) {
    TaskStatus.TODO -> MaterialTheme.colorScheme.secondary
    TaskStatus.PLANNING -> MaterialTheme.colorScheme.primary
    TaskStatus.IN_PROGRESS -> SeqraColors.warning
    TaskStatus.DONE -> SeqraColors.success
}
