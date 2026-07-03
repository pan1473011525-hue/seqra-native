package com.seqra.mobile

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.navigation.SeqraTab
import com.seqra.mobile.ui.board.BoardScreen
import com.seqra.mobile.ui.detail.TaskDetailScreen
import com.seqra.mobile.ui.settings.SettingsScreen
import com.seqra.mobile.ui.theme.SeqraTheme
import com.seqra.mobile.ui.todo.TodoScreen
import com.seqra.mobile.viewmodel.SeqraViewModel
import com.seqra.mobile.viewmodel.SyncUiState

class MainActivity : ComponentActivity() {
    private val viewModel: SeqraViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            SeqraTheme {
                val state by viewModel.uiState.collectAsState()
                SeqraApp(
                    state = state,
                    onServerInput = viewModel::updateServerInput,
                    onSaveServer = viewModel::saveServer,
                    onTestConnection = viewModel::testConnection,
                    onTestPairingAddress = viewModel::testConnectionForAddress,
                    onSavePairingAddress = viewModel::savePairingAddress,
                    onPullTasks = viewModel::pullTasks,
                    onPushTasks = viewModel::pushTasks,
                    onAddDraft = viewModel::addDraftTask,
                    onSaveTaskQuickEdit = viewModel::updateTaskQuickEdit,
                    onFeedbackShown = viewModel::clearFeedbackMessage,
                )
            }
        }
    }
}

@Composable
private fun SeqraApp(
    state: SyncUiState,
    onServerInput: (String) -> Unit,
    onSaveServer: () -> Unit,
    onTestConnection: () -> Unit,
    onTestPairingAddress: (String, String) -> Unit,
    onSavePairingAddress: (String, String) -> Unit,
    onPullTasks: () -> Unit,
    onPushTasks: () -> Unit,
    onAddDraft: () -> Unit,
    onSaveTaskQuickEdit: (String, TaskStatus, Int, String?) -> Unit,
    onFeedbackShown: () -> Unit,
) {
    var selectedTab by rememberSaveable { mutableStateOf(SeqraTab.Board) }
    var selectedTaskId by rememberSaveable { mutableStateOf<String?>(null) }

    BackHandler(enabled = selectedTaskId != null) {
        selectedTaskId = null
    }

    BackHandler(enabled = selectedTaskId == null && selectedTab != SeqraTab.Board) {
        selectedTab = SeqraTab.Board
    }

    Scaffold(
        bottomBar = {
            if (selectedTaskId == null) {
                NavigationBar {
                    SeqraTab.entries.forEach { tab ->
                        NavigationBarItem(
                            selected = selectedTab == tab,
                            onClick = { selectedTab = tab },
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
                    onSaveQuickEdit = { status, progress, note ->
                        onSaveTaskQuickEdit(detailTaskId, status, progress, note)
                    },
                )
            } else {
                when (selectedTab) {
                    SeqraTab.Board -> BoardScreen(
                        tasks = state.activeTasks,
                        onNewTask = onAddDraft,
                        onOpenTask = { selectedTaskId = it },
                    )
                    SeqraTab.Todo -> TodoScreen(
                        tasks = state.activeTasks,
                        onOpenTask = { selectedTaskId = it },
                    )
                    SeqraTab.Settings -> SettingsScreen(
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
