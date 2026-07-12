package com.seqra.mobile.ui.navigation

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.navigation.SeqraTab
import com.seqra.mobile.ui.dashboard.DashboardScreen
import com.seqra.mobile.ui.detail.TaskDetailScreen
import com.seqra.mobile.ui.editor.TaskEditorScreen
import com.seqra.mobile.ui.recyclebin.RecycleBinScreen
import com.seqra.mobile.ui.settings.SettingsScreen
import com.seqra.mobile.ui.summary.SummaryScreen
import com.seqra.mobile.ui.sync.SyncScreen
import com.seqra.mobile.ui.today.TodayScreen
import com.seqra.mobile.ui.todo.TodoScreen
import com.seqra.mobile.ui.theme.SeqraColors
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.viewmodel.SyncUiState

object SeqraRoutes {
    const val DASHBOARD = "dashboard"
    const val TASKS = "tasks"
    const val SETTINGS = "settings"
    const val TASK_NEW = "task/new"
    const val TASK_EDIT = "task/{taskId}/edit"
    const val RECYCLE_BIN = "recycle-bin"
    const val TODAY = "today"
    const val SUMMARY = "summary"
    const val SYNC = "sync"

    fun taskEdit(taskId: String) = "task/$taskId/edit"
}

@Composable
fun SeqraNavHost(
    state: SyncUiState,
    onServerInput: (String) -> Unit,
    onSaveServer: () -> Unit,
    onTestConnection: () -> Unit,
    onTestPairingAddress: (String, String) -> Unit,
    onSavePairingAddress: (String, String) -> Unit,
    onPullTasks: () -> Unit,
    onPushTasks: () -> Unit,
    onSaveTaskQuickEdit: (String, TaskStatus, String?) -> Unit,
    onCreateTask: (SeqraTask) -> Unit,
    onUpdateTask: (SeqraTask) -> Unit,
    onSoftDeleteTask: (String) -> Unit,
    onRestoreTask: (String) -> Unit,
    onPermanentlyDeleteTask: (String) -> Unit,
    onAddDailyPlacement: (String, String) -> Unit,
    onRemoveDailyPlacement: (String, String, String) -> Unit,
    onFeedbackShown: () -> Unit,
) {
    val navController = rememberNavController()
    val navBackStackEntry by navController.currentBackStackEntryAsState()
    val currentRoute = navBackStackEntry?.destination?.route
    val isMainTab = currentRoute in listOf(SeqraRoutes.DASHBOARD, SeqraRoutes.TODAY, SeqraRoutes.TASKS, SeqraRoutes.SETTINGS)

    var selectedTaskId by rememberSaveable { mutableStateOf<String?>(null) }

    BackHandler(enabled = selectedTaskId != null) {
        selectedTaskId = null
    }

    Scaffold(
        bottomBar = {
            if (isMainTab && selectedTaskId == null) {
                Surface(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 18.dp, vertical = 8.dp),
                    shape = RoundedCornerShape(29.dp),
                    color = Color.White.copy(alpha = 0.92f),
                    tonalElevation = 0.dp,
                    shadowElevation = 8.dp,
                    border = BorderStroke(1.dp, SeqraColors.tabStroke),
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(5.dp),
                    ) {
                        SeqraTab.entries.forEach { tab ->
                            val selected = currentRoute == tab.route
                            Surface(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(46.dp),
                                onClick = {
                                    if (currentRoute != tab.route) {
                                        navController.navigate(tab.route) {
                                            popUpTo(navController.graph.findStartDestination().id) {
                                                saveState = true
                                            }
                                            launchSingleTop = true
                                            restoreState = true
                                        }
                                    }
                                },
                                shape = RoundedCornerShape(23.dp),
                                color = Color.Transparent,
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(23.dp))
                                        .background(
                                            if (selected) {
                                                Brush.linearGradient(
                                                    listOf(Color(0xFF3B82F6), Color(0xFF5E9BFF)),
                                                )
                                            } else {
                                                Brush.linearGradient(listOf(Color.Transparent, Color.Transparent))
                                            },
                                        ),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                ) {
                                    Spacer(Modifier.height(5.dp))
                                    Icon(
                                        tab.icon,
                                        contentDescription = tab.title,
                                        modifier = Modifier.size(18.dp),
                                        tint = if (selected) Color.White else SeqraColors.tabInactive,
                                    )
                                    Spacer(Modifier.height(3.dp))
                                    Text(
                                        tab.title,
                                        color = if (selected) Color.White else SeqraColors.tabInactive,
                                        style = androidx.compose.material3.MaterialTheme.typography.labelSmall,
                                        fontWeight = FontWeight.SemiBold,
                                    )
                                }
                            }
                            if (tab != SeqraTab.entries.last()) {
                                Spacer(Modifier.width(0.dp))
                            }
                        }
                    }
                }
            }
        },
    ) { padding ->
        Box(Modifier.padding(padding)) {
            val detailTaskId = selectedTaskId
            if (detailTaskId != null) {
                val task = state.tasks.firstOrNull { it.id == detailTaskId && it.deletedAt == null }
                TaskDetailScreen(
                    task = task,
                    onBack = { selectedTaskId = null },
                    onSaveQuickEdit = { status, note ->
                        onSaveTaskQuickEdit(detailTaskId, status, note)
                    },
                    onEdit = {
                        selectedTaskId = null
                        navController.navigate(SeqraRoutes.taskEdit(detailTaskId))
                    },
                    onDelete = {
                        onSoftDeleteTask(detailTaskId)
                        selectedTaskId = null
                    },
                )
            } else {
                NavHost(
                    navController = navController,
                    startDestination = SeqraRoutes.DASHBOARD,
                ) {
                    composable(SeqraRoutes.DASHBOARD) {
                        DashboardScreen(
                            activeTasks = state.activeTasks,
                            onNewTask = { navController.navigate(SeqraRoutes.TASK_NEW) },
                            onOpenTask = { selectedTaskId = it },
                        )
                    }
                    composable(SeqraRoutes.TODAY) {
                        TodayScreen(
                            activeTasks = state.activeTasks,
                            dailyPlacements = state.dailyPlacements,
                            onOpenTask = { selectedTaskId = it },
                            onSummary = { navController.navigate(SeqraRoutes.SUMMARY) },
                            onAddDailyPlacement = onAddDailyPlacement,
                            onRemoveDailyPlacement = onRemoveDailyPlacement,
                        )
                    }
                    composable(SeqraRoutes.TASKS) {
                        TodoScreen(
                            tasks = state.activeTasks,
                            onOpenTask = { selectedTaskId = it },
                        )
                    }
                    composable(SeqraRoutes.SETTINGS) {
                        SettingsScreen(
                            state = state,
                            onServerInput = onServerInput,
                            onSaveServer = onSaveServer,
                            onTestConnection = onTestConnection,
                            onTestPairingAddress = onTestPairingAddress,
                            onSavePairingAddress = onSavePairingAddress,
                            onPullTasks = onPullTasks,
                            onPushTasks = onPushTasks,
                            onRecycleBin = { navController.navigate(SeqraRoutes.RECYCLE_BIN) },
                            onFeedbackShown = onFeedbackShown,
                        )
                    }
                    composable(SeqraRoutes.TASK_NEW) {
                        TaskEditorScreen(
                            existingTask = null,
                            modules = state.modules,
                            onSave = { task ->
                                onCreateTask(task)
                                navController.popBackStack()
                            },
                            onBack = { navController.popBackStack() },
                        )
                    }
                    composable(
                        route = SeqraRoutes.TASK_EDIT,
                        arguments = listOf(navArgument("taskId") { type = NavType.StringType }),
                    ) { backStackEntry ->
                        val taskId = backStackEntry.arguments?.getString("taskId")
                        val task = state.tasks.firstOrNull { it.id == taskId }
                        TaskEditorScreen(
                            existingTask = task,
                            modules = state.modules,
                            onSave = { updated ->
                                onUpdateTask(updated)
                                navController.popBackStack()
                            },
                            onBack = { navController.popBackStack() },
                        )
                    }
                    composable(SeqraRoutes.RECYCLE_BIN) {
                        RecycleBinScreen(
                            deletedTasks = state.deletedTasks,
                            onRestore = { id -> onRestoreTask(id) },
                            onPermanentlyDelete = { id -> onPermanentlyDeleteTask(id) },
                            onBack = { navController.popBackStack() },
                        )
                    }
                    composable(SeqraRoutes.SUMMARY) {
                        SummaryScreen(
                            tasks = state.tasks,
                            onBack = { navController.popBackStack() },
                            onOpenTask = { selectedTaskId = it },
                        )
                    }
                    composable(SeqraRoutes.SYNC) {
                        SyncScreen(
                            state = state,
                            onPullTasks = onPullTasks,
                            onPushTasks = onPushTasks,
                            onBack = { navController.popBackStack() },
                        )
                    }
                }
            }
        }
    }
}
