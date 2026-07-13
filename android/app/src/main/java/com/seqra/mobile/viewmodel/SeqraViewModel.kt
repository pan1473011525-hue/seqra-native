package com.seqra.mobile.viewmodel

import android.app.Application
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.util.Log
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.seqra.mobile.data.local.PairingInfo
import com.seqra.mobile.data.local.PendingConflictQueue
import com.seqra.mobile.data.local.SettingsDataStore
import com.seqra.mobile.notification.DeadlineReminderScheduler
import com.seqra.mobile.notification.SeqraNotificationManager
import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.ConnectionFailureKind
import com.seqra.mobile.data.model.ConnectionState
import com.seqra.mobile.data.model.SeqraModule
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.SyncState
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import com.seqra.mobile.data.model.PairingPayload
import com.seqra.mobile.data.model.PairedServerProfile
import com.seqra.mobile.data.model.PairingVerificationState
import com.seqra.mobile.data.model.defaultProgress
import com.seqra.mobile.data.model.needsPush
import com.seqra.mobile.data.remote.SeqraApiClient
import com.seqra.mobile.data.remote.SeqraApiException
import com.seqra.mobile.data.repository.PairingRepository
import com.seqra.mobile.data.repository.ConflictDetectionMapper
import com.seqra.mobile.data.repository.TaskRepository
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

data class SyncUiState(
    val pairing: PairingInfo = PairingInfo(),
    val serverInput: String = "",
    val tasks: List<SeqraTask> = emptyList(),
    val modules: List<SeqraModule> = emptyList(),
    val dailyPlacements: List<DailyTaskPlacement> = emptyList(),
    val isWorking: Boolean = false,
    val lastStatus: String = "尚未同步",
    val lastError: String? = null,
    val lastHealth: String? = null,
    val connectionState: ConnectionState = ConnectionState.UNCONFIGURED,
    val syncState: SyncState = SyncState.IDLE,
    val lastCheckedAt: String? = null,
    val lastConnectedAt: String? = null,
    val pendingDailyPlacementCount: Int = 0,
    val failedDailyPlacementCount: Int = 0,
    val dailyPlacementSyncError: String? = null,
    val lastPullText: String? = null,
    val feedbackMessage: String? = null,
    val pairingCandidate: PairingPayload? = null,
    val pairingVerificationState: PairingVerificationState = PairingVerificationState.IDLE,
    val pairingVerificationMessage: String? = null,
    val pairedServerProfiles: List<PairedServerProfile> = emptyList(),
    val activeProfileId: String? = null,
) {
    val isPaired: Boolean get() = pairing.serverUrl.isNotBlank()
    val isConnected: Boolean get() = connectionState == ConnectionState.CONNECTED
    val pendingCount: Int get() = tasks.count { it.needsPush() }
    val hasLocalChanges: Boolean get() = pendingCount > 0
    val activeTasks: List<SeqraTask> get() = tasks.filter { it.deletedAt == null }
    val deletedTasks: List<SeqraTask> get() = tasks.filter { it.deletedAt != null }
    val conflictTasks: List<SeqraTask> get() = tasks.filter { it.syncStatus == TaskSyncStatus.CONFLICT }
}

class SeqraViewModel(application: Application) : AndroidViewModel(application) {
    private val apiClient = SeqraApiClient()
    private val settingsDataStore = SettingsDataStore(application)
    private val pairingRepository = PairingRepository(settingsDataStore, apiClient)
    private val taskRepository = TaskRepository(apiClient, settingsDataStore)
    private val pendingConflictQueue = PendingConflictQueue(settingsDataStore)
    private val deadlineReminderScheduler = DeadlineReminderScheduler(application, settingsDataStore)
    private val notificationManager = SeqraNotificationManager(application)
    private val localState = MutableStateFlow(SyncUiState())
    private val healthMutex = Mutex()
    private val connectivityManager = application.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    private var healthLoopJob: Job? = null
    private var activeServerUrl = ""
    private var serverGeneration = 0L
    private var isForeground = false
    private var lastHealthCheckAtMs = 0L
    private val profileState = combine(
        settingsDataStore.pairedServerProfiles,
        settingsDataStore.activeProfileId,
    ) { profiles, activeId -> profiles to activeId }
    private val networkCallback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            if (isForeground) checkConnectionInBackground()
        }

        override fun onLost(network: Network) {
            if (!hasValidatedNetwork()) {
                updateConnectionIfCurrent(activeServerUrl, serverGeneration) {
                    it.copy(connectionState = ConnectionState.DISCONNECTED)
                }
            }
        }
    }

    init {
        runCatching {
            connectivityManager.registerDefaultNetworkCallback(networkCallback)
        }.onFailure { Log.w("SeqraSync", "Unable to register network callback", it) }
        viewModelScope.launch {
            taskRepository.restoreCachedTasks()
        }
        viewModelScope.launch {
            combine(taskRepository.tasks, settingsDataStore.notificationPreferences) { tasks, preferences ->
                tasks to preferences
            }.collect { (tasks, preferences) ->
                deadlineReminderScheduler.sync(tasks, preferences)
            }
        }
        viewModelScope.launch {
            pairingRepository.pairingInfo
                .distinctUntilChanged()
                .collect { pairing ->
                    val nextUrl = pairing.serverUrl.trim().trimEnd('/')
                    if (nextUrl == activeServerUrl) return@collect
                    activeServerUrl = nextUrl
                    serverGeneration += 1
                    healthLoopJob?.cancel()
                    lastHealthCheckAtMs = 0L
                    localState.value = localState.value.copy(
                        connectionState = if (nextUrl.isBlank()) ConnectionState.UNCONFIGURED else ConnectionState.IDLE,
                        lastCheckedAt = null,
                        lastConnectedAt = null,
                        lastHealth = null,
                    )
                    viewModelScope.launch { taskRepository.restoreCachedTasks() }
                    if (isForeground && nextUrl.isNotBlank()) startHealthLoop(nextUrl, serverGeneration)
                }
        }
    }

    private val baseUiState: StateFlow<SyncUiState> = combine(
        pairingRepository.pairingInfo,
        localState,
        taskRepository.tasks,
        taskRepository.modules,
        taskRepository.dailyPlacements,
    ) { pairing, state, tasks, modules, dailyPlacements ->
        state.copy(
            pairing = pairing,
            serverInput = state.serverInput.ifBlank { pairing.serverUrl },
            connectionState = if (pairing.serverUrl.isBlank()) ConnectionState.UNCONFIGURED else state.connectionState,
            tasks = tasks,
            modules = modules,
            dailyPlacements = dailyPlacements,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), SyncUiState())

    val uiState: StateFlow<SyncUiState> = combine(
        baseUiState,
        taskRepository.pendingDailyPlacementMutations,
        profileState,
    ) { state, mutations, profiles ->
        state.copy(
            pendingDailyPlacementCount = mutations.count { it.state != com.seqra.mobile.data.model.MutationState.SYNCING },
            failedDailyPlacementCount = mutations.count { it.state == com.seqra.mobile.data.model.MutationState.FAILED },
            dailyPlacementSyncError = mutations.firstOrNull { it.state == com.seqra.mobile.data.model.MutationState.FAILED }?.lastError,
            pairedServerProfiles = profiles.first,
            activeProfileId = profiles.second,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), SyncUiState())

    fun onAppForegrounded() {
        isForeground = true
        val url = activeServerUrl
        if (url.isNotBlank()) startHealthLoop(url, serverGeneration)
    }

    fun onAppBackgrounded() {
        isForeground = false
        healthLoopJob?.cancel()
        healthLoopJob = null
    }

    fun updateServerInput(value: String) {
        localState.value = localState.value.copy(serverInput = value)
    }

    fun saveServer() {
        val input = localState.value.serverInput
        val validation = validateServerUrl(input)
        if (validation != null) {
            showValidationError(validation)
            return
        }
        viewModelScope.launch {
            runAction("已保存电脑地址") {
                pairingRepository.saveServerUrl(input)
                localState.value = localState.value.copy(lastError = null, lastStatus = "已保存电脑地址，正在检测")
            }
        }
    }

    fun savePairingAddress(ip: String, port: String) {
        val validation = validateIpPort(ip, port)
        if (validation != null) {
            showValidationError(validation)
            return
        }
        val url = "http://${ip.trim()}:${port.trim()}"
        localState.value = localState.value.copy(serverInput = url)
        viewModelScope.launch {
            runAction("已保存电脑地址") {
                pairingRepository.saveServerUrl(url)
                localState.value = localState.value.copy(lastError = null, lastStatus = "已保存 ${ip.trim()}:${port.trim()}，正在检测")
            }
        }
    }

    fun testConnection() {
        viewModelScope.launch {
            checkConnection(activeServerUrl, manual = true, expectedGeneration = serverGeneration)
        }
    }

    fun testConnectionForAddress(ip: String, port: String) {
        val validation = validateIpPort(ip, port)
        if (validation != null) {
            showValidationError(validation)
            return
        }
        val url = "http://${ip.trim()}:${port.trim()}"
        localState.value = localState.value.copy(serverInput = url)
        viewModelScope.launch {
            checkConnection(url, manual = true, expectedGeneration = serverGeneration, updateCurrentState = url == activeServerUrl)
        }
    }

    fun checkPairingCandidate(payload: PairingPayload) {
        localState.value = localState.value.copy(
            pairingCandidate = null,
            pairingVerificationState = PairingVerificationState.CHECKING,
            pairingVerificationMessage = "正在验证电脑端服务…",
            lastError = null,
        )
        viewModelScope.launch {
            runCatching { pairingRepository.testConnection(payload.serverUrl) }
                .onSuccess { health ->
                    val identity = health.serverId?.let { " · $it" }.orEmpty()
                    localState.value = localState.value.copy(
                        pairingCandidate = payload,
                        pairingVerificationState = PairingVerificationState.READY_FOR_CONFIRMATION,
                        pairingVerificationMessage = "已找到 Seqra 服务${identity}，请确认配对",
                        lastError = null,
                    )
                }
                .onFailure { error ->
                    val message = friendlyError(error)
                    localState.value = localState.value.copy(
                        pairingCandidate = null,
                        pairingVerificationState = PairingVerificationState.REJECTED,
                        pairingVerificationMessage = message,
                        lastError = message,
                    )
                }
        }
    }

    fun confirmPairingCandidate() {
        val candidate = localState.value.pairingCandidate ?: return
        localState.value = localState.value.copy(
            pairingVerificationState = PairingVerificationState.SAVING,
            pairingVerificationMessage = "正在保存配对…",
            lastError = null,
        )
        viewModelScope.launch {
            runCatching {
                val verification = candidate.pairingCode?.let {
                    pairingRepository.verifyPairing(candidate.serverUrl, it, Build.MODEL)
                }
                val now = timeFormatter.format(LocalDateTime.now())
                val health = pairingRepository.testConnection(candidate.serverUrl)
                settingsDataStore.savePairedServerProfile(
                    PairedServerProfile(
                        id = health.serverId ?: candidate.serverUrl,
                        serverUrl = candidate.serverUrl,
                        displayName = candidate.serverName,
                        instanceId = health.serverId,
                        lastConnectedAt = now,
                        lastUsedAt = now,
                        createdAt = now,
                    ),
                    verification?.deviceId,
                )
                taskRepository.restoreCachedTasks()
                candidate.serverUrl to now
            }.onSuccess { (url, checkedAt) ->
                activeServerUrl = url
                serverGeneration += 1
                localState.value = localState.value.copy(
                    pairingCandidate = null,
                    pairingVerificationState = PairingVerificationState.IDLE,
                    pairingVerificationMessage = "配对成功，正在拉取初始数据",
                    serverInput = url,
                    connectionState = ConnectionState.CONNECTED,
                    lastCheckedAt = checkedAt,
                    lastConnectedAt = checkedAt,
                    lastError = null,
                    lastStatus = "配对成功",
                    feedbackMessage = "配对成功",
                )
                pullTasks()
            }.onFailure { error ->
                val message = friendlyError(error)
                localState.value = localState.value.copy(
                    pairingVerificationState = PairingVerificationState.REJECTED,
                    pairingVerificationMessage = message,
                    lastError = message,
                )
            }
        }
    }

    fun cancelPairingCandidate() {
        localState.value = localState.value.copy(
            pairingCandidate = null,
            pairingVerificationState = PairingVerificationState.IDLE,
            pairingVerificationMessage = null,
        )
    }

    fun clearActivePairing() {
        viewModelScope.launch {
            settingsDataStore.clearActivePairing()
            taskRepository.restoreCachedTasks()
            localState.value = localState.value.copy(
                pairingCandidate = null,
                pairingVerificationState = PairingVerificationState.IDLE,
                pairingVerificationMessage = null,
                lastStatus = "已解除当前配对",
                feedbackMessage = "已解除当前配对，历史配置和缓存已保留",
            )
        }
    }

    fun activatePairedProfile(profile: PairedServerProfile) {
        viewModelScope.launch {
            settingsDataStore.activatePairedServerProfile(profile)
            taskRepository.restoreCachedTasks()
            localState.value = localState.value.copy(
                lastStatus = "已切换电脑，正在检测",
                feedbackMessage = "已切换电脑",
            )
        }
    }

    fun pullTasks() {
        viewModelScope.launch {
            runAction("拉取成功", syncState = SyncState.PULLING) {
                val serverUrl = currentServerUrl()
                val remoteTasks = taskRepository.pullTasks(serverUrl)
                localState.value = localState.value.copy(
                    connectionState = ConnectionState.CONNECTED,
                    lastConnectedAt = timeFormatter.format(LocalDateTime.now()),
                    syncState = SyncState.SUCCESS,
                    lastStatus = "已从电脑拉取 ${remoteTasks.count { it.deletedAt == null }} 项任务，${taskRepository.dailyPlacements.value.count { it.deletedAt == null }} 条今日排布",
                    lastPullText = "最近拉取：${timeFormatter.format(LocalDateTime.now())}",
                    lastError = null,
                )
                if (settingsDataStore.notificationPreferences.first().syncEnabled) {
                    notificationManager.showSyncResult("同步完成", "已同步 ${remoteTasks.count { it.deletedAt == null }} 项任务")
                }
                syncDailyPlacementMutations(serverUrl, manual = false)
            }
        }
    }

    fun addDraftTask() {
        viewModelScope.launch {
            val task = taskRepository.addAndroidDraft()
            if (task == null) {
                localState.value = localState.value.copy(
                    lastStatus = "暂无模块",
                    lastError = "暂无模块，请先从电脑拉取模块数据",
                    feedbackMessage = "暂无模块，请先从电脑拉取模块数据",
                )
            } else {
                localState.value = localState.value.copy(
                    lastStatus = "已创建 1 条待推送任务",
                    lastError = null,
                    feedbackMessage = "已新增一条任务",
                )
            }
        }
    }

    fun updateTaskQuickEdit(taskId: String, status: TaskStatus, note: String?) {
        val task = uiState.value.tasks.firstOrNull { it.id == taskId }
        if (task == null) {
            localState.value = localState.value.copy(
                lastStatus = "任务不存在或已被删除",
                lastError = "任务不存在或已被删除",
            )
            return
        }
        val updated = task.copy(
            status = status,
            progress = status.defaultProgress,
            note = note?.trim()?.ifBlank { null },
        )
        viewModelScope.launch {
            taskRepository.updateTaskLocally(updated)
            localState.value = localState.value.copy(
                lastStatus = "已修改，待推送",
                lastError = null,
            )
        }
    }

    fun clearFeedbackMessage() {
        if (localState.value.feedbackMessage != null) {
            localState.value = localState.value.copy(feedbackMessage = null)
        }
    }

    fun createTask(task: SeqraTask) {
        viewModelScope.launch {
            taskRepository.createTask(task)
            localState.value = localState.value.copy(
                lastStatus = "已创建任务",
                feedbackMessage = "已创建新任务",
                lastError = null,
            )
        }
    }

    fun updateTask(task: SeqraTask) {
        viewModelScope.launch {
            taskRepository.updateTask(task)
            localState.value = localState.value.copy(
                lastStatus = "已保存",
                feedbackMessage = "任务已保存",
                lastError = null,
            )
        }
    }

    fun softDeleteTask(taskId: String) {
        viewModelScope.launch {
            taskRepository.softDeleteTask(taskId)
            localState.value = localState.value.copy(
                lastStatus = "已删除",
                feedbackMessage = "任务已移至回收站",
                lastError = null,
            )
        }
    }

    fun restoreTask(taskId: String) {
        viewModelScope.launch {
            taskRepository.restoreTask(taskId)
            localState.value = localState.value.copy(
                lastStatus = "已恢复",
                feedbackMessage = "任务已恢复",
                lastError = null,
            )
        }
    }

    fun permanentlyDeleteTask(taskId: String) {
        viewModelScope.launch {
            taskRepository.permanentlyDeleteTask(taskId)
            localState.value = localState.value.copy(
                lastStatus = "已永久删除",
                feedbackMessage = "任务已永久删除",
                lastError = null,
            )
        }
    }

    fun addDailyPlacement(date: String, taskId: String) {
        viewModelScope.launch {
            val placement = taskRepository.addTaskToDailyBoard(date, taskId)
            localState.value = if (placement == null) {
                localState.value.copy(
                    lastStatus = "添加失败",
                    lastError = "任务无法加入今日",
                    feedbackMessage = "任务无法加入今日",
                )
            } else {
                localState.value.copy(
                    lastStatus = "已加入今日",
                    feedbackMessage = "已加入今日",
                    lastError = null,
                )
            }
        }
    }

    fun removeDailyPlacement(placementId: String, date: String, taskId: String) {
        viewModelScope.launch {
            taskRepository.removeTaskFromDailyBoard(placementId, date, taskId)
            localState.value = localState.value.copy(
                lastStatus = "已从今日移除",
                feedbackMessage = "已从今日移除",
                lastError = null,
            )
        }
    }

    fun reorderDailyPlacement(date: String, orderedPlacementIds: List<String>) {
        viewModelScope.launch {
            taskRepository.reorderDailyBoard(date, orderedPlacementIds)
            localState.value = localState.value.copy(
                lastStatus = "今日任务顺序已更新，待同步",
                lastError = null,
            )
        }
    }

    fun retryPendingDailyPlacementMutations() {
        viewModelScope.launch {
            syncDailyPlacementMutations(activeServerUrl, manual = true)
        }
    }

    fun pushTasks() {
        viewModelScope.launch {
            runAction("推送完成", syncState = SyncState.PUSHING) {
                val serverUrl = currentServerUrl()
                val pairing = uiState.value.pairing
                val localTasksBeforePush = taskRepository.tasks.value
                val result = taskRepository.pushTasks(serverUrl, pairing.deviceId)
                val remoteTasksForConflicts = fetchRemoteTasksForConflictEnrichment(serverUrl, result)
                val conflictReport = ConflictDetectionMapper.mapAndEnqueue(
                    localTasks = localTasksBeforePush,
                    result = result,
                    remoteTasks = remoteTasksForConflicts,
                    serverUrl = serverUrl,
                    createdAt = DateTimeFormatter.ISO_INSTANT.format(java.time.Instant.now()),
                    queue = pendingConflictQueue,
                )
                if (conflictReport.missingRemoteSnapshots > 0 ||
                    conflictReport.malformedItems > 0 ||
                    conflictReport.unknownLocalTasks > 0
                ) {
                    Log.w(
                        "SeqraSync",
                        "Conflict mapping incomplete: " +
                            "missingRemote=${conflictReport.missingRemoteSnapshots}, " +
                            "malformed=${conflictReport.malformedItems}, " +
                            "unknownLocal=${conflictReport.unknownLocalTasks}",
                    )
                }
                localState.value = localState.value.copy(
                    connectionState = ConnectionState.CONNECTED,
                    lastConnectedAt = timeFormatter.format(LocalDateTime.now()),
                    syncState = SyncState.SUCCESS,
                    lastStatus = "推送完成：成功 ${result.accepted.size} 项，冲突/失败 ${result.rejected.size} 项",
                    lastError = result.rejected.firstOrNull()?.reason?.let(::friendlyServerReason),
                )
                if (settingsDataStore.notificationPreferences.first().syncEnabled) {
                    notificationManager.showSyncResult("同步完成", "已同步 ${result.accepted.size} 项任务")
                }
                syncDailyPlacementMutations(serverUrl, manual = false)
            }
        }
    }

    fun refreshConflictSnapshots() {
        viewModelScope.launch {
            val serverUrl = runCatching { currentServerUrl() }.getOrNull() ?: return@launch
            val existing = pendingConflictQueue.load(serverUrl)
            if (existing.none { it.remoteTaskSnapshot == null }) return@launch
            val remoteTasks = runCatching { apiClient.fetchTasks(serverUrl).tasks }
                .onFailure { Log.w("SeqraSync", "Conflict remote snapshot refresh failed", it) }
                .getOrNull()
                ?: return@launch
            val enriched = ConflictDetectionMapper.enrichRemoteSnapshots(existing, remoteTasks)
            enriched.filterIndexed { index, snapshot ->
                existing[index].remoteTaskSnapshot == null && snapshot.remoteTaskSnapshot != null
            }.forEach { snapshot -> pendingConflictQueue.upsert(serverUrl, snapshot) }
            val filled = enriched.count { it.remoteTaskSnapshot != null } - existing.count { it.remoteTaskSnapshot != null }
            if (filled > 0) {
                localState.value = localState.value.copy(
                    lastStatus = "已补齐 $filled 项冲突远端版本",
                    lastError = null,
                )
            }
        }
    }

    private suspend fun fetchRemoteTasksForConflictEnrichment(
        serverUrl: String,
        result: com.seqra.mobile.data.remote.PushResult,
    ): List<SeqraTask> {
        if (result.rejected.none(ConflictDetectionMapper::isVersionConflict)) return emptyList()
        return runCatching { apiClient.fetchTasks(serverUrl).tasks }
            .onFailure { Log.w("SeqraSync", "Conflict remote snapshot enrichment failed", it) }
            .getOrDefault(emptyList())
    }

    fun resolveConflictKeepLocal(taskId: String) {
        viewModelScope.launch {
            runAction("已提交手机版本，等待同步", syncState = SyncState.PUSHING) {
                val serverUrl = currentServerUrl()
                val pairing = uiState.value.pairing
                taskRepository.prepareConflictKeepLocal(taskId)
                    ?: error("冲突任务不存在")
                try {
                    val localTasksBeforePush = taskRepository.tasks.value
                    val result = taskRepository.pushTasks(serverUrl, pairing.deviceId)
                    ConflictDetectionMapper.mapAndEnqueue(
                        localTasks = localTasksBeforePush,
                        result = result,
                        serverUrl = serverUrl,
                        createdAt = DateTimeFormatter.ISO_INSTANT.format(java.time.Instant.now()),
                        queue = pendingConflictQueue,
                    )
                    if (result.rejected.any { it.id == taskId }) {
                        error("电脑版本已更新，请重新选择")
                    }
                } catch (error: Throwable) {
                    taskRepository.markConflict(taskId)
                    throw error
                }
                pendingConflictQueue.remove(serverUrl, taskId)
                localState.value = localState.value.copy(
                    connectionState = ConnectionState.CONNECTED,
                    syncState = SyncState.SUCCESS,
                    lastStatus = "手机版本已提交",
                    lastError = null,
                )
            }
        }
    }

    fun resolveConflictKeepRemote(taskId: String) {
        viewModelScope.launch {
            runAction("已采用电脑版本") {
                val serverUrl = currentServerUrl()
                val snapshot = pendingConflictQueue.load(serverUrl).firstOrNull { it.taskId == taskId }
                    ?: error("冲突记录不存在")
                taskRepository.applyConflictRemote(snapshot)
                    ?: error("暂无完整电脑版本，无法覆盖本地任务")
                pendingConflictQueue.remove(serverUrl, taskId)
                localState.value = localState.value.copy(
                    syncState = SyncState.SUCCESS,
                    lastStatus = "已采用电脑版本",
                    lastError = null,
                )
            }
        }
    }

    fun showPairingPlaceholder() {
        localState.value = localState.value.copy(
            lastStatus = "请输入电脑端 IP 和端口完成配对",
            lastError = null,
            feedbackMessage = "请输入电脑端 IP 和端口",
        )
    }

    private fun currentServerUrl(): String {
        val input = uiState.value.pairing.serverUrl.ifBlank { localState.value.serverInput }
        if (input.isBlank()) error("请先输入电脑端 IP / 端口")
        return if (input.startsWith("http://") || input.startsWith("https://")) {
            input.trim().trimEnd('/')
        } else {
            "http://${input.trim().trimEnd('/')}"
        }
    }

    private fun startHealthLoop(url: String, generation: Long) {
        healthLoopJob?.cancel()
        healthLoopJob = viewModelScope.launch {
            while (isActive && isForeground && activeServerUrl == url && serverGeneration == generation) {
                checkConnection(url, manual = false, expectedGeneration = generation)
                delay(20_000)
            }
        }
    }

    private fun checkConnectionInBackground() {
        val url = activeServerUrl
        if (!isForeground || url.isBlank()) return
        viewModelScope.launch {
            checkConnection(url, manual = false, expectedGeneration = serverGeneration)
        }
    }

    private suspend fun checkConnection(
        url: String,
        manual: Boolean,
        expectedGeneration: Long,
        updateCurrentState: Boolean = true,
    ) {
        if (url.isBlank() || (updateCurrentState && !isCurrentServer(url, expectedGeneration))) return
        healthMutex.withLock {
            if (updateCurrentState && !isCurrentServer(url, expectedGeneration)) return@withLock
            if (updateCurrentState) {
                localState.value = localState.value.copy(
                    connectionState = ConnectionState.CHECKING,
                    lastError = null,
                )
            }
            val checkedAt = timeFormatter.format(LocalDateTime.now())
            runCatching { pairingRepository.testConnection(url) }
                .onSuccess { health ->
                    if (updateCurrentState && isCurrentServer(url, expectedGeneration)) {
                        lastHealthCheckAtMs = System.currentTimeMillis()
                        localState.value = localState.value.copy(
                            connectionState = ConnectionState.CONNECTED,
                            lastCheckedAt = checkedAt,
                            lastConnectedAt = checkedAt,
                            lastHealth = listOf(health.name, health.version, health.syncGuardVersion)
                                .filter { it.isNotBlank() }
                                .joinToString(" / "),
                            lastError = null,
                            lastStatus = "连接检测成功",
                            feedbackMessage = if (manual) "连接成功" else localState.value.feedbackMessage,
                        )
                        viewModelScope.launch {
                            syncDailyPlacementMutations(url, manual = false)
                        }
                    } else if (manual) {
                        localState.value = localState.value.copy(
                            lastStatus = "连接检测成功",
                            feedbackMessage = "连接成功",
                        )
                    }
                }
                .onFailure { error ->
                    val kind = (error as? SeqraApiException)?.kind ?: ConnectionFailureKind.NETWORK
                    if (updateCurrentState && isCurrentServer(url, expectedGeneration)) {
                        localState.value = localState.value.copy(
                            connectionState = com.seqra.mobile.data.model.connectionStateAfterFailure(kind),
                            lastCheckedAt = checkedAt,
                            lastError = friendlyError(error),
                            lastStatus = "连接检测失败",
                            feedbackMessage = if (manual) "无法连接到已配对电脑" else localState.value.feedbackMessage,
                        )
                    } else if (manual) {
                        localState.value = localState.value.copy(
                            lastStatus = "连接检测失败",
                            lastError = friendlyError(error),
                            feedbackMessage = "无法连接到已配对电脑",
                        )
                    }
                }
        }
    }

    private fun isCurrentServer(url: String, generation: Long): Boolean =
        activeServerUrl == url && serverGeneration == generation

    private suspend fun syncDailyPlacementMutations(serverUrl: String, manual: Boolean) {
        if (serverUrl.isBlank()) return
        localState.value = localState.value.copy(isWorking = true, syncState = SyncState.PUSHING)
        val result = taskRepository.syncPendingDailyPlacementMutations(serverUrl, manual)
        val error = result.error
        if (error == null) {
            localState.value = localState.value.copy(
                isWorking = false,
                syncState = SyncState.SUCCESS,
                connectionState = if (result.succeeded > 0) ConnectionState.CONNECTED else localState.value.connectionState,
                lastConnectedAt = if (result.succeeded > 0) timeFormatter.format(LocalDateTime.now()) else localState.value.lastConnectedAt,
                lastStatus = if (result.succeeded > 0) "今日任务已同步 ${result.succeeded} 项" else localState.value.lastStatus,
                lastError = null,
                feedbackMessage = if (manual && result.succeeded > 0) "今日任务同步完成" else localState.value.feedbackMessage,
            )
        } else {
            val kind = (error as? SeqraApiException)?.kind ?: ConnectionFailureKind.NETWORK
            localState.value = localState.value.copy(
                isWorking = false,
                syncState = SyncState.FAILED,
                connectionState = com.seqra.mobile.data.model.connectionStateAfterFailure(kind),
                lastError = friendlyError(error),
                lastStatus = "今日任务同步失败，${result.remaining} 项待重试",
                feedbackMessage = if (manual) "今日任务同步失败" else localState.value.feedbackMessage,
            )
        }
    }

    private fun updateConnectionIfCurrent(url: String, generation: Long, transform: (SyncUiState) -> SyncUiState) {
        if (url.isNotBlank() && isCurrentServer(url, generation)) {
            localState.value = transform(localState.value)
        }
    }

    private fun hasValidatedNetwork(): Boolean {
        val network = connectivityManager.activeNetwork ?: return false
        val capabilities = connectivityManager.getNetworkCapabilities(network) ?: return false
        return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }

    override fun onCleared() {
        healthLoopJob?.cancel()
        runCatching { connectivityManager.unregisterNetworkCallback(networkCallback) }
        super.onCleared()
    }

    private suspend fun runAction(successStatus: String, syncState: SyncState? = null, block: suspend () -> Unit) {
        val previousStatus = localState.value.lastStatus
        localState.value = localState.value.copy(
            isWorking = true,
            lastError = null,
            feedbackMessage = null,
            syncState = syncState ?: localState.value.syncState,
        )
        runCatching { block() }
            .onSuccess {
                if (localState.value.lastStatus == previousStatus) {
                    localState.value = localState.value.copy(lastStatus = successStatus)
                }
                localState.value = localState.value.copy(feedbackMessage = localState.value.lastStatus)
            }
            .onFailure { error ->
                Log.e("SeqraSync", "Android sync operation failed", error)
                val friendlyError = friendlyError(error)
                localState.value = localState.value.copy(
                    lastStatus = "同步失败",
                    lastError = friendlyError,
                    connectionState = com.seqra.mobile.data.model.connectionStateAfterFailure(
                        (error as? SeqraApiException)?.kind ?: ConnectionFailureKind.NETWORK,
                    ),
                    syncState = if (syncState != null) SyncState.FAILED else localState.value.syncState,
                    feedbackMessage = "操作失败：$friendlyError",
                )
            }
        localState.value = localState.value.copy(isWorking = false)
    }

    private fun validateServerUrl(value: String): String? {
        val hostPort = value.removePrefix("http://").removePrefix("https://")
        return validateIpPort(hostPort.substringBefore(":"), hostPort.substringAfter(":", ""))
    }

    private fun validateIpPort(ip: String, port: String): String? {
        if (ip.trim().isBlank()) return "IP 不能为空"
        if (port.trim().isBlank()) return "端口不能为空"
        if (port.trim().toIntOrNull() == null) return "端口必须是数字"
        return null
    }

    private fun showValidationError(message: String) {
        localState.value = localState.value.copy(
            lastStatus = "地址无效",
            lastError = message,
            connectionState = if (activeServerUrl.isBlank()) ConnectionState.UNCONFIGURED else ConnectionState.ERROR,
            feedbackMessage = message,
        )
    }

    private fun friendlyServerReason(reason: String): String =
        when (reason) {
            "version_conflict" -> "任务版本冲突"
            "missing id" -> "任务缺少 ID"
            else -> reason
        }

    private fun friendlyError(error: Throwable): String {
        val raw = error.localizedMessage ?: error.toString()
        return when {
            raw.contains("timeout", ignoreCase = true) || raw.contains("timed out", ignoreCase = true) -> "请求超时"
            raw.contains("Failed to connect", ignoreCase = true) || raw.contains("ECONNREFUSED", ignoreCase = true) -> "无法连接电脑端服务"
            raw.contains("Unable to resolve host", ignoreCase = true) || raw.contains("No address associated", ignoreCase = true) -> "地址无效"
            raw.startsWith("HTTP") -> "服务返回异常"
            else -> raw.take(80)
        }
    }

    companion object {
        private val timeFormatter: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")
    }
}
