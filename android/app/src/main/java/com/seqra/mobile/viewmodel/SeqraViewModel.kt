package com.seqra.mobile.viewmodel

import android.app.Application
import android.util.Log
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.seqra.mobile.data.local.PairingInfo
import com.seqra.mobile.data.local.SettingsDataStore
import com.seqra.mobile.data.model.DailyTaskPlacement
import com.seqra.mobile.data.model.SeqraModule
import com.seqra.mobile.data.model.SeqraTask
import com.seqra.mobile.data.model.TaskStatus
import com.seqra.mobile.data.model.TaskSyncStatus
import com.seqra.mobile.data.model.defaultProgress
import com.seqra.mobile.data.model.needsPush
import com.seqra.mobile.data.remote.SeqraApiClient
import com.seqra.mobile.data.repository.PairingRepository
import com.seqra.mobile.data.repository.TaskRepository
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

enum class ConnectionStatus(val label: String) {
    UNPAIRED("未配对"),
    CHECKING("检测中"),
    CONNECTED("已连接"),
    FAILED("连接失败"),
}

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
    val connectionStatus: ConnectionStatus = ConnectionStatus.UNPAIRED,
    val lastPullText: String? = null,
    val feedbackMessage: String? = null,
) {
    val isPaired: Boolean get() = pairing.serverUrl.isNotBlank()
    val isConnected: Boolean get() = connectionStatus == ConnectionStatus.CONNECTED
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
    private val localState = MutableStateFlow(SyncUiState())

    init {
        viewModelScope.launch {
            taskRepository.restoreCachedTasks()
        }
    }

    val uiState: StateFlow<SyncUiState> = combine(
        pairingRepository.pairingInfo,
        localState,
        taskRepository.tasks,
        taskRepository.modules,
        taskRepository.dailyPlacements,
    ) { pairing, state, tasks, modules, dailyPlacements ->
        state.copy(
            pairing = pairing,
            serverInput = state.serverInput.ifBlank { pairing.serverUrl },
            connectionStatus = if (!pairing.serverUrl.isBlank()) state.connectionStatus else ConnectionStatus.UNPAIRED,
            tasks = tasks,
            modules = modules,
            dailyPlacements = dailyPlacements,
        )
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), SyncUiState())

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
                localState.value = localState.value.copy(
                    connectionStatus = ConnectionStatus.FAILED,
                    lastError = null,
                    lastStatus = "已保存电脑地址，可点击测试连接",
                )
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
                localState.value = localState.value.copy(
                    connectionStatus = ConnectionStatus.FAILED,
                    lastError = null,
                    lastStatus = "已保存 ${ip.trim()}:${port.trim()}",
                )
            }
        }
    }

    fun testConnection() {
        viewModelScope.launch {
            runAction("连接成功", markChecking = true) {
                val serverUrl = currentServerUrl()
                val health = pairingRepository.testConnection(serverUrl)
                localState.value = localState.value.copy(
                    lastHealth = listOf(health.name, health.version, health.syncGuardVersion)
                        .filter { it.isNotBlank() }
                        .joinToString(" / "),
                    connectionStatus = ConnectionStatus.CONNECTED,
                    lastError = null,
                )
            }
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
            runAction("连接成功", markChecking = true) {
                val health = pairingRepository.testConnection(url)
                localState.value = localState.value.copy(
                    lastHealth = listOf(health.name, health.version, health.syncGuardVersion)
                        .filter { it.isNotBlank() }
                        .joinToString(" / "),
                    connectionStatus = ConnectionStatus.CONNECTED,
                    lastError = null,
                )
            }
        }
    }

    fun pullTasks() {
        viewModelScope.launch {
            runAction("拉取成功") {
                val serverUrl = currentServerUrl()
                val remoteTasks = taskRepository.pullTasks(serverUrl)
                localState.value = localState.value.copy(
                    lastStatus = "已从电脑拉取 ${remoteTasks.count { it.deletedAt == null }} 项任务，${taskRepository.dailyPlacements.value.count { it.deletedAt == null }} 条今日排布",
                    lastPullText = "最近拉取：${timeFormatter.format(LocalDateTime.now())}",
                    lastError = null,
                )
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
            val placement = taskRepository.addDailyPlacement(date, taskId)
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
            taskRepository.removeDailyPlacement(placementId, date, taskId)
            localState.value = localState.value.copy(
                lastStatus = "已从今日移除",
                feedbackMessage = "已从今日移除",
                lastError = null,
            )
        }
    }

    fun pushTasks() {
        viewModelScope.launch {
            runAction("推送完成") {
                val serverUrl = currentServerUrl()
                val pairing = uiState.value.pairing
                val result = taskRepository.pushTasks(serverUrl, pairing.deviceId)
                localState.value = localState.value.copy(
                    lastStatus = "推送完成：成功 ${result.accepted.size} 项，冲突/失败 ${result.rejected.size} 项",
                    lastError = result.rejected.firstOrNull()?.reason?.let(::friendlyServerReason),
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
        val input = localState.value.serverInput.ifBlank { uiState.value.pairing.serverUrl }
        if (input.isBlank()) error("请先输入电脑端 IP / 端口")
        return if (input.startsWith("http://") || input.startsWith("https://")) {
            input.trim().trimEnd('/')
        } else {
            "http://${input.trim().trimEnd('/')}"
        }
    }

    private suspend fun runAction(successStatus: String, markChecking: Boolean = false, block: suspend () -> Unit) {
        val previousStatus = localState.value.lastStatus
        localState.value = localState.value.copy(
            isWorking = true,
            lastError = null,
            feedbackMessage = null,
            connectionStatus = if (markChecking) ConnectionStatus.CHECKING else localState.value.connectionStatus,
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
                    connectionStatus = if (markChecking || localState.value.connectionStatus == ConnectionStatus.CHECKING) {
                        ConnectionStatus.FAILED
                    } else {
                        localState.value.connectionStatus
                    },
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
            connectionStatus = ConnectionStatus.FAILED,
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
