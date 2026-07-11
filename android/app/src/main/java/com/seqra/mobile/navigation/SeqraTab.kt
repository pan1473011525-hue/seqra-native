package com.seqra.mobile.navigation

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.SpaceDashboard
import androidx.compose.material.icons.filled.TaskAlt
import androidx.compose.ui.graphics.vector.ImageVector

enum class SeqraTab(val title: String, val route: String, val icon: ImageVector) {
    Board("看板", "dashboard", Icons.Filled.SpaceDashboard),
    Todo("待办", "tasks", Icons.Filled.TaskAlt),
    Settings("设置", "settings", Icons.Filled.Settings),
}
