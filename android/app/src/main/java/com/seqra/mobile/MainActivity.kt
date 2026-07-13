package com.seqra.mobile

import android.os.Bundle
import android.graphics.Color
import android.content.res.Configuration
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.ui.Modifier
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.seqra.mobile.notification.SeqraNotificationManager
import com.seqra.mobile.ui.navigation.SeqraNavHost
import com.seqra.mobile.ui.theme.SeqraTheme
import com.seqra.mobile.ui.theme.SeqraResponsiveRoot
import com.seqra.mobile.viewmodel.SeqraViewModel

class MainActivity : ComponentActivity() {
    private val viewModel: SeqraViewModel by viewModels()

    override fun onStart() {
        super.onStart()
        viewModel.onAppForegrounded()
    }

    override fun onStop() {
        viewModel.onAppBackgrounded()
        super.onStop()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.navigationBarColor = Color.TRANSPARENT
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P) {
            window.navigationBarDividerColor = Color.TRANSPARENT
        }
        window.statusBarColor = Color.TRANSPARENT
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
        }
        val isDarkMode = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        WindowInsetsControllerCompat(window, window.decorView).apply {
            isAppearanceLightStatusBars = !isDarkMode
            isAppearanceLightNavigationBars = !isDarkMode
        }
        SeqraNotificationManager(applicationContext).createChannels()
        setContent {
            SeqraTheme {
                SeqraResponsiveRoot {
                    Surface(
                        modifier = Modifier.fillMaxSize(),
                        color = MaterialTheme.colorScheme.background,
                    ) {
                        val state by viewModel.uiState.collectAsState()
                        SeqraNavHost(
                        state = state,
                        onServerInput = viewModel::updateServerInput,
                        onSaveServer = viewModel::saveServer,
                        onTestConnection = viewModel::testConnection,
                        onTestPairingAddress = viewModel::testConnectionForAddress,
                        onSavePairingAddress = viewModel::savePairingAddress,
                        onCheckPairingCandidate = viewModel::checkPairingCandidate,
                        onConfirmPairing = viewModel::confirmPairingCandidate,
                        onCancelPairingCandidate = viewModel::cancelPairingCandidate,
                        onClearActivePairing = viewModel::clearActivePairing,
                        onActivatePairedProfile = viewModel::activatePairedProfile,
                        onPullTasks = viewModel::pullTasks,
                        onPushTasks = viewModel::pushTasks,
                        onRefreshConflictSnapshots = viewModel::refreshConflictSnapshots,
                        onResolveConflictKeepLocal = viewModel::resolveConflictKeepLocal,
                        onResolveConflictKeepRemote = viewModel::resolveConflictKeepRemote,
                        onSaveTaskQuickEdit = viewModel::updateTaskQuickEdit,
                        onCreateTask = viewModel::createTask,
                        onUpdateTask = viewModel::updateTask,
                        onSoftDeleteTask = viewModel::softDeleteTask,
                        onRestoreTask = viewModel::restoreTask,
                        onPermanentlyDeleteTask = viewModel::permanentlyDeleteTask,
                        onAddDailyPlacement = viewModel::addDailyPlacement,
                        onRemoveDailyPlacement = viewModel::removeDailyPlacement,
                        onReorderDailyPlacement = viewModel::reorderDailyPlacement,
                        onRetryDailyPlacementSync = viewModel::retryPendingDailyPlacementMutations,
                        onFeedbackShown = viewModel::clearFeedbackMessage,
                        )
                    }
                }
            }
        }
    }
}
