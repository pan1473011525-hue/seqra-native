package com.seqra.mobile.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraRadius

@Composable
fun StatusPill(status: TaskStatus) {
    Text(
        text = status.label,
        modifier = Modifier
            .clip(RoundedCornerShape(SeqraRadius.pill))
            .background(statusColor(status).copy(alpha = 0.14f))
            .padding(horizontal = 10.dp, vertical = 5.dp),
        color = statusColor(status),
        style = MaterialTheme.typography.labelMedium,
        fontWeight = FontWeight.SemiBold,
    )
}

@Composable
private fun statusColor(status: TaskStatus) = when (status) {
    TaskStatus.TODO -> SeqraColors.info
    TaskStatus.PLANNING -> SeqraColors.warning
    TaskStatus.IN_PROGRESS -> MaterialTheme.colorScheme.primary
    TaskStatus.DONE -> SeqraColors.success
}
