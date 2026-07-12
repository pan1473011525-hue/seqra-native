package com.seqra.mobile

import android.os.Bundle
import android.graphics.Color
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import com.seqra.mobile.notification.SeqraNotificationManager
import com.seqra.mobile.ui.navigation.SeqraNavHost
import com.seqra.mobile.ui.theme.SeqraTheme
import com.seqra.mobile.viewmodel.SeqraViewModel

class MainActivity : ComponentActivity() {
    private val viewModel: SeqraViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.navigationBarColor = Color.TRANSPARENT
        window.navigationBarDividerColor = Color.TRANSPARENT
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
        }
        SeqraNotificationManager(applicationContext).createChannels()
        setContent {
            SeqraTheme {
                val state by viewModel.uiState.collectAsState()
                SeqraNavHost(
                    state = state,
                    onServerInput = viewModel::updateServerInput,
                    onSaveServer = viewModel::saveServer,
                    onTestConnection = viewModel::testConnection,
                    onTestPairingAddress = viewModel::testConnectionForAddress,
                    onSavePairingAddress = viewModel::savePairingAddress,
                    onPullTasks = viewModel::pullTasks,
                    onPushTasks = viewModel::pushTasks,
                    onSaveTaskQuickEdit = viewModel::updateTaskQuickEdit,
                    onCreateTask = viewModel::createTask,
                    onUpdateTask = viewModel::updateTask,
                    onSoftDeleteTask = viewModel::softDeleteTask,
                    onRestoreTask = viewModel::restoreTask,
                    onPermanentlyDeleteTask = viewModel::permanentlyDeleteTask,
                    onAddDailyPlacement = viewModel::addDailyPlacement,
                    onRemoveDailyPlacement = viewModel::removeDailyPlacement,
                    onFeedbackShown = viewModel::clearFeedbackMessage,
                )
            }
        }
    }
}
