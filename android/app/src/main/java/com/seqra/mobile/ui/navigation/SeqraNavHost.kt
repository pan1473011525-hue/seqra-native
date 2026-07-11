package com.seqra.mobile.ui.navigation

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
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
    onFeedbackShown: () -> Unit,
) {
    val navController = rememberNavController()
    val navBackStackEntry by navController.currentBackStackEntryAsState()
    val currentRoute = navBackStackEntry?.destination?.route
    val isMainTab = currentRoute in listOf(SeqraRoutes.DASHBOARD, SeqraRoutes.TASKS, SeqraRoutes.SETTINGS)

    var selectedTaskId by rememberSaveable { mutableStateOf<String?>(null) }

    BackHandler(enabled = selectedTaskId != null) {
        selectedTaskId = null
    }

    Scaffold(
        bottomBar = {
            if (isMainTab && selectedTaskId == null) {
                NavigationBar {
                    SeqraTab.entries.forEach { tab ->
                        NavigationBarItem(
                            selected = currentRoute == tab.route,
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
                            icon = { Icon(tab.icon, contentDescription = tab.title) },
                            label = { Text(tab.title) },
                        )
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
                            onToday = { navController.navigate(SeqraRoutes.TODAY) },
                            onTodo = {
                                navController.navigate(SeqraRoutes.TASKS) {
                                    popUpTo(SeqraRoutes.DASHBOARD) { saveState = true }
                                    launchSingleTop = true
                                    restoreState = true
                                }
                            },
                            onSummary = { navController.navigate(SeqraRoutes.SUMMARY) },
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
                            onSync = { navController.navigate(SeqraRoutes.SYNC) },
                            onFeedbackShown = onFeedbackShown,
                        )
                    }
                    composable(SeqraRoutes.TASK_NEW) {
                        TaskEditorScreen(
                            existingTask = null,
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
                    composable(SeqraRoutes.TODAY) {
                        TodayScreen(
                            activeTasks = state.activeTasks,
                            onNewTask = { navController.navigate(SeqraRoutes.TASK_NEW) },
                            onOpenTask = { selectedTaskId = it },
                            onBack = { navController.popBackStack() },
                        )
                    }
                    composable(SeqraRoutes.SUMMARY) {
                        SummaryScreen(
                            tasks = state.tasks,
                            onBack = { navController.popBackStack() },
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
