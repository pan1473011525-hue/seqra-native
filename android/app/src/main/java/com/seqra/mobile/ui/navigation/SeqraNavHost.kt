package com.seqra.mobile.ui.navigation

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Scaffold
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalContext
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
import com.seqra.mobile.data.model.PairingPayload
import com.seqra.mobile.data.model.PairedServerProfile
import com.seqra.mobile.data.local.PendingConflictQueue
import com.seqra.mobile.data.local.SettingsDataStore
import com.seqra.mobile.navigation.SeqraTab
import com.seqra.mobile.ui.dashboard.DashboardScreen
import com.seqra.mobile.ui.detail.TaskDetailScreen
import com.seqra.mobile.ui.editor.TaskEditorScreen
import com.seqra.mobile.ui.recyclebin.RecycleBinScreen
import com.seqra.mobile.ui.settings.SettingsScreen
import com.seqra.mobile.ui.settings.NotificationSettingsScreen
import com.seqra.mobile.ui.settings.AboutScreen
import com.seqra.mobile.ui.summary.SummaryScreen
import com.seqra.mobile.ui.sync.SyncScreen
import com.seqra.mobile.ui.sync.ConflictListScreen
import com.seqra.mobile.ui.today.TodayScreen
import com.seqra.mobile.ui.todo.TodoScreen
import com.seqra.mobile.ui.components.SeqraLiquidTabBar
import com.seqra.mobile.ui.components.rememberSeqraLiquidBarController
import com.seqra.mobile.ui.theme.SeqraSpacing
import com.seqra.mobile.ui.theme.LocalSeqraResponsiveDimensions
import com.seqra.mobile.ui.theme.SeqraResponsiveContent
import com.seqra.mobile.ui.theme.ThemeMode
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
    const val CONFLICTS = "sync-conflicts"
    const val NOTIFICATION_SETTINGS = "notification-settings"
    const val ABOUT = "about"

    fun taskEdit(taskId: String) = "task/$taskId/edit"
}

@Composable
fun SeqraNavHost(
    state: SyncUiState,
    themeMode: ThemeMode,
    onThemeModeChange: (ThemeMode) -> Unit,
    onServerInput: (String) -> Unit,
    onSaveServer: () -> Unit,
    onTestConnection: () -> Unit,
    onTestPairingAddress: (String, String) -> Unit,
    onSavePairingAddress: (String, String) -> Unit,
    onCheckPairingCandidate: (PairingPayload) -> Unit,
    onConfirmPairing: () -> Unit,
    onCancelPairingCandidate: () -> Unit,
    onClearActivePairing: () -> Unit,
    onActivatePairedProfile: (PairedServerProfile) -> Unit,
    onPullTasks: () -> Unit,
    onPushTasks: () -> Unit,
    onRefreshConflictSnapshots: () -> Unit,
    onResolveConflictKeepLocal: (String) -> Unit,
    onResolveConflictKeepRemote: (String) -> Unit,
    onSaveTaskQuickEdit: (String, TaskStatus, String?) -> Unit,
    onCreateTask: (SeqraTask) -> Unit,
    onUpdateTask: (SeqraTask) -> Unit,
    onSoftDeleteTask: (String) -> Unit,
    onRestoreTask: (String) -> Unit,
    onPermanentlyDeleteTask: (String) -> Unit,
    onAddDailyPlacement: (String, String) -> Unit,
    onRemoveDailyPlacement: (String, String, String) -> Unit,
    onReorderDailyPlacement: (String, List<String>) -> Unit,
    onRetryDailyPlacementSync: () -> Unit,
    onFeedbackShown: () -> Unit,
) {
    val navController = rememberNavController()
    val navBackStackEntry by navController.currentBackStackEntryAsState()
    val currentRoute = navBackStackEntry?.destination?.route
    val isMainTab = currentRoute in listOf(SeqraRoutes.DASHBOARD, SeqraRoutes.TODAY, SeqraRoutes.TASKS, SeqraRoutes.SETTINGS)

    var selectedTaskId by rememberSaveable { mutableStateOf<String?>(null) }
    val liquidBarController = rememberSeqraLiquidBarController()
    val density = LocalDensity.current
    val navigationInset = with(density) { WindowInsets.navigationBars.getBottom(this).toDp() }
    val responsive = LocalSeqraResponsiveDimensions.current
    val contentBottomPadding = responsive.liquidBarExpandedHeight + navigationInset + responsive.sectionSpacing
    val context = LocalContext.current.applicationContext
    val conflictQueue = remember(context) {
        PendingConflictQueue(SettingsDataStore(context))
    }
    var conflictSnapshots by remember { mutableStateOf(emptyList<com.seqra.mobile.data.model.TaskConflictSnapshot>()) }
    val isConflictRoute = currentRoute == SeqraRoutes.SETTINGS ||
        currentRoute == SeqraRoutes.CONFLICTS ||
        currentRoute?.startsWith("sync-conflicts/") == true
    val isConflictViewerRoute = currentRoute == SeqraRoutes.CONFLICTS ||
        currentRoute?.startsWith("sync-conflicts/") == true

    LaunchedEffect(state.pairing.serverUrl, currentRoute, state.lastStatus) {
        conflictSnapshots = if (isConflictRoute && state.pairing.serverUrl.isNotBlank()) {
            conflictQueue.load(state.pairing.serverUrl)
        } else {
            emptyList()
        }
    }

    LaunchedEffect(state.pairing.serverUrl, currentRoute) {
        if (isConflictViewerRoute && state.pairing.serverUrl.isNotBlank()) {
            onRefreshConflictSnapshots()
        }
    }

    LaunchedEffect(currentRoute) {
        liquidBarController.expand()
        liquidBarController.pauseInteraction(false)
    }

    BackHandler(enabled = selectedTaskId != null) {
        selectedTaskId = null
    }

    Box(modifier = Modifier.fillMaxSize()) {
        Scaffold(
            modifier = Modifier.fillMaxSize(),
            containerColor = Color.Transparent,
            contentWindowInsets = WindowInsets.statusBars,
        ) { padding ->
            SeqraResponsiveContent(
                modifier = Modifier.fillMaxSize().padding(padding),
                maxWidth = responsive.contentMaxWidth,
            ) {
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
                )
            } else {
                NavHost(
                    navController = navController,
                    startDestination = SeqraRoutes.DASHBOARD,
                    modifier = Modifier
                        .fillMaxSize()
                        .background(MaterialTheme.colorScheme.background),
                ) {
                    composable(SeqraRoutes.DASHBOARD) {
                        DashboardScreen(
                            activeTasks = state.activeTasks,
                            liquidBarController = liquidBarController,
                            contentBottomPadding = contentBottomPadding,
                            onNewTask = { navController.navigate(SeqraRoutes.TASK_NEW) },
                            onOpenTask = { selectedTaskId = it },
                            onDeleteTask = onSoftDeleteTask,
                        )
                    }
                    composable(SeqraRoutes.TODAY) {
                        TodayScreen(
                            activeTasks = state.activeTasks,
                            dailyPlacements = state.dailyPlacements,
                            liquidBarController = liquidBarController,
                            contentBottomPadding = contentBottomPadding,
                            onOpenTask = { selectedTaskId = it },
                            onSummary = { navController.navigate(SeqraRoutes.SUMMARY) },
                            onAddDailyPlacement = onAddDailyPlacement,
                            onRemoveDailyPlacement = onRemoveDailyPlacement,
                            pendingDailyPlacementCount = state.pendingDailyPlacementCount,
                            failedDailyPlacementCount = state.failedDailyPlacementCount,
                            onRetryDailyPlacementSync = onRetryDailyPlacementSync,
                        )
                    }
                    composable(SeqraRoutes.TASKS) {
                        TodoScreen(
                            tasks = state.activeTasks,
                            liquidBarController = liquidBarController,
                            contentBottomPadding = contentBottomPadding,
                            onOpenTask = { selectedTaskId = it },
                            onDeleteTask = onSoftDeleteTask,
                        )
                    }
                    composable(SeqraRoutes.SETTINGS) {
                        SettingsScreen(
                            state = state,
                            themeMode = themeMode,
                            onThemeModeChange = onThemeModeChange,
                            liquidBarController = liquidBarController,
                            contentBottomPadding = contentBottomPadding,
                            onServerInput = onServerInput,
                            onSaveServer = onSaveServer,
                            onTestConnection = onTestConnection,
                            onTestPairingAddress = onTestPairingAddress,
                            onSavePairingAddress = onSavePairingAddress,
                            onCheckPairingCandidate = onCheckPairingCandidate,
                            onConfirmPairing = onConfirmPairing,
                            onCancelPairingCandidate = onCancelPairingCandidate,
                            onClearActivePairing = onClearActivePairing,
                            onActivatePairedProfile = onActivatePairedProfile,
                            onPullTasks = onPullTasks,
                            onPushTasks = onPushTasks,
                            onRetryDailyPlacementSync = onRetryDailyPlacementSync,
                            onRecycleBin = { navController.navigate(SeqraRoutes.RECYCLE_BIN) },
                            conflictSnapshots = conflictSnapshots,
                            onOpenConflictViewer = { navController.navigate(SeqraRoutes.CONFLICTS) },
                            onOpenNotificationSettings = { navController.navigate(SeqraRoutes.NOTIFICATION_SETTINGS) },
                            onOpenAbout = { navController.navigate(SeqraRoutes.ABOUT) },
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
                            liquidBarController = liquidBarController,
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
                    composable(SeqraRoutes.CONFLICTS) {
                        ConflictListScreen(
                            snapshots = conflictSnapshots,
                            onBack = { navController.popBackStack() },
                            resolving = state.isWorking,
                            errorMessage = state.lastError,
                            onKeepLocal = onResolveConflictKeepLocal,
                            onKeepRemote = onResolveConflictKeepRemote,
                        )
                    }
                    composable(SeqraRoutes.NOTIFICATION_SETTINGS) {
                        NotificationSettingsScreen(onBack = { navController.popBackStack() })
                    }
                    composable(SeqraRoutes.ABOUT) {
                        AboutScreen(onBack = { navController.popBackStack() })
                    }
                }
            }
        }
        }
        if (isMainTab && selectedTaskId == null) {
            val liquidBarHorizontalInset = if (responsive.screenHorizontalPadding < SeqraSpacing.md) SeqraSpacing.md else responsive.screenHorizontalPadding
            Box(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .windowInsetsPadding(WindowInsets.navigationBars)
                    .fillMaxWidth()
                    .height(responsive.liquidBarExpandedHeight + responsive.sectionSpacing)
                    .clickable(
                        indication = null,
                        interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() },
                        onClick = {},
                    ),
            )
            Box(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .windowInsetsPadding(WindowInsets.navigationBars)
                    .fillMaxWidth()
                    .padding(start = liquidBarHorizontalInset, end = liquidBarHorizontalInset, bottom = responsive.sectionSpacing / 2),
                contentAlignment = Alignment.Center,
            ) {
                SeqraLiquidTabBar(
                    current = SeqraTab.entries.first { it.route == currentRoute },
                    collapsed = liquidBarController.state == com.seqra.mobile.ui.components.SeqraLiquidBarState.Collapsed,
                    onCollapsedChange = { collapsed ->
                        if (!collapsed) liquidBarController.expand()
                    },
                    modifier = Modifier.widthIn(max = responsive.liquidBarMaxWidth).fillMaxWidth(),
                    onSelect = { tab ->
                        if (currentRoute != tab.route) {
                            navController.navigate(tab.route) {
                                popUpTo(navController.graph.findStartDestination().id) { saveState = true }
                                launchSingleTop = true
                                restoreState = true
                            }
                        }
                    },
                )
            }
        }
    }
}
