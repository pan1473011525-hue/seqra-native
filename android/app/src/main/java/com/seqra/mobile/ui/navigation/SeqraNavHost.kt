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
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.navigation.SeqraTab
import com.seqra.mobile.ui.board.BoardScreen
import com.seqra.mobile.ui.detail.TaskDetailScreen
import com.seqra.mobile.ui.settings.SettingsScreen
import com.seqra.mobile.ui.todo.TodoScreen
import com.seqra.mobile.viewmodel.SyncUiState

object SeqraRoutes {
    const val DASHBOARD = "dashboard"
    const val TASKS = "tasks"
    const val SETTINGS = "settings"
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
    onAddDraft: () -> Unit,
    onSaveTaskQuickEdit: (String, TaskStatus, String?) -> Unit,
    onFeedbackShown: () -> Unit,
) {
    val navController = rememberNavController()
    val navBackStackEntry by navController.currentBackStackEntryAsState()
    val currentRoute = navBackStackEntry?.destination?.route

    var selectedTaskId by rememberSaveable { mutableStateOf<String?>(null) }

    BackHandler(enabled = selectedTaskId != null) {
        selectedTaskId = null
    }

    Scaffold(
        bottomBar = {
            if (selectedTaskId == null) {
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
                TaskDetailScreen(
                    task = state.tasks.firstOrNull { it.id == detailTaskId && it.deletedAt == null },
                    onBack = { selectedTaskId = null },
                    onSaveQuickEdit = { status, note ->
                        onSaveTaskQuickEdit(detailTaskId, status, note)
                    },
                )
            } else {
                NavHost(
                    navController = navController,
                    startDestination = SeqraRoutes.DASHBOARD,
                ) {
                    composable(SeqraRoutes.DASHBOARD) {
                        BoardScreen(
                            tasks = state.activeTasks,
                            onNewTask = onAddDraft,
                            onOpenTask = { selectedTaskId = it },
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
                            onFeedbackShown = onFeedbackShown,
                        )
                    }
                }
            }
        }
    }
}
