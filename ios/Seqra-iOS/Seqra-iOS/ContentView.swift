import SwiftUI
import SwiftData
import UIKit
import UserNotifications
import Combine

private let seqraTabBarAnimation = Animation.easeOut(duration: 0.20)
private let seqraQuickAnimation = Animation.easeOut(duration: 0.18)
private let seqraSegmentAnimation = Animation.easeOut(duration: 0.16)
private let seqraListAnimation = Animation.easeOut(duration: 0.22)
private let seqraSelectionInset: CGFloat = 4

private enum SeqraHaptics {
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TaskItem.dueDate, order: .forward) private var tasks: [TaskItem]

    @State private var selectedTab: AppTab = .board
    @State private var boardPeriod: BoardPeriod = .week
    @State private var selectedDate = Date()
    @State private var sortMode: SortMode = .deadline
    @State private var searchText = ""
    @State private var editorRoute: TaskEditorRoute?
    @State private var detailTask: TaskItem?
    @State private var showScanner = false
    @State private var pairingMessage: String?
    @State private var pairingSuccess = false
    @State private var isPaired: Bool = UserDefaults.standard.string(forKey: "seqra.serverURL") != nil
    @State private var isDesktopConnected = false
    @State private var connectionCheckTimer = Timer.publish(every: 8, on: .main, in: .common).autoconnect()
    @State private var isPulling = false
    @State private var isPushing = false
    @State private var isCheckingConflicts = false
    @State private var syncMessage: String?
    @State private var pulledVisibleTasks: [TaskItem] = []
    @State private var pulledDeletedTasks: [TaskItem] = []
    @State private var colorSchemeChoice: ColorSchemeChoice = ColorSchemeChoice.load()
    @State private var isTabBarCollapsed = false
    @State private var isSettingsDetailPresented = false
    @State private var isTodayDetailPresented = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle()
                .fill(appBackground)
                .ignoresSafeArea()

            Group {
                switch selectedTab {
                case .board:
                    BoardScreen(
                        tasks: boardTasks,
                        activeTasks: activeTasks,
                        selectedDate: $selectedDate,
                        period: $boardPeriod,
                        sortMode: $sortMode,
                        searchText: $searchText,
                        onAdd: openNewTask,
                        onOpen: openTaskDetail,
                        onEdit: openEditTask,
                        onDelete: markDeleted
                    )
                case .today:
                    NavigationStack {
                        TodayScreen(tasks: activeTasks, onOpen: openTaskDetail, onEdit: openEditTask,
                                    onDetailVisibilityChange: { isVisible in
                            withAnimation(seqraTabBarAnimation) { isTodayDetailPresented = isVisible }
                        })
                    }
                case .todo:
                    TodoScreen(
                        tasks: todoTasks,
                        onOpen: openTaskDetail,
                        onEdit: openEditTask,
                        onDelete: markDeleted
                    )
                case .settings:
                    SettingsScreen(
                        isPaired: isPaired,
                        isDesktopConnected: isDesktopConnected,
                        isPulling: isPulling,
                        isPushing: isPushing,
                        isCheckingConflicts: isCheckingConflicts,
                        syncMessage: syncMessage,
                        conflictTasks: conflictTasks,
                        allTasks: tasks,
                        deletedTasks: sortTasks(deletedTasks, by: .deadline),
                        colorSchemeChoice: $colorSchemeChoice,
                        onPair: { showScanner = true },
                        onCheckConflicts: checkDesktopConflicts,
                        onRefreshConflictSnapshots: refreshConflictSnapshots,
                        onPull: pullFromDesktop,
                        onPush: pushToDesktop,
                        onKeepLocalConflicts: keepLocalConflicts,
                        onUseDesktopConflicts: useDesktopConflicts,
                        onRestore: restoreDeleted,
                        onDetailVisibilityChange: { isVisible in
                            withAnimation(seqraTabBarAnimation) {
                                isSettingsDetailPresented = isVisible
                            }
                        }
                    )
                }
            }
            .safeAreaPadding(.bottom, isSettingsDetailPresented ? 0 : (isTabBarCollapsed ? 48 : 74))
            .animation(seqraTabBarAnimation, value: isTabBarCollapsed)
            .simultaneousGesture(
                DragGesture(minimumDistance: 22)
                    .onEnded { value in
                        guard !isSettingsDetailPresented else { return }
                        if value.translation.height < -28 {
                            SeqraHaptics.selection()
                            withAnimation(seqraTabBarAnimation) {
                                isTabBarCollapsed = true
                            }
                        } else if value.translation.height > 28 {
                            SeqraHaptics.selection()
                            withAnimation(seqraTabBarAnimation) {
                                isTabBarCollapsed = false
                            }
                        }
                    }
            )

            if !isSettingsDetailPresented && !isTodayDetailPresented {
                LiquidFlatTabBar(
                    selectedTab: $selectedTab,
                    isCollapsed: $isTabBarCollapsed
                )
                .padding(.horizontal, 18)
                .padding(.bottom, 4)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .preferredColorScheme(colorSchemeChoice.scheme)
        .onAppear {
            let restoredCache = restorePulledTaskCache()
            if !isPaired {
                SeedData.seedIfEmpty(context: modelContext)
            } else if !restoredCache && tasks.isEmpty {
                hydrateFromDesktopOnLaunchIfNeeded()
            }
            refreshDeadlineReminders()
        }
        .onChange(of: selectedTab) { _, newTab in
            if newTab != .settings {
                isSettingsDetailPresented = false
            } else {
                checkDesktopConnection()
            }
        }
        .onReceive(connectionCheckTimer) { _ in
            if selectedTab == .settings { checkDesktopConnection() }
        }
        .sheet(isPresented: $showScanner) {
            QRScannerView { code in
                handleScan(code)
            }
        }
        .sheet(item: $editorRoute) { route in
            TaskEditorView(
                task: route.task,
                modelContext: modelContext,
                onSaved: handleSavedTask
            )
        }
        .sheet(item: $detailTask) { task in
            TaskDetailView(
                task: task,
                onEdit: {
                    detailTask = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        openEditTask(task)
                    }
                },
                onApply: { status, note in
                    applyDetailUpdate(task, status: status, note: note)
                }
            )
        }
        .alert(pairingSuccess ? "配对成功" : "配对失败", isPresented: Binding(
            get: { pairingMessage != nil },
            set: { if !$0 { pairingMessage = nil } }
        )) {
            Button("确定") { pairingMessage = nil }
        } message: {
            Text(pairingMessage ?? "")
        }
    }

    private var appBackground: LinearGradient {
        SeqraIOSPalette.appBackground
    }

    private var activeTasks: [TaskItem] {
        let queuedDeletedIDs = Set(PendingDeleteQueue.load().map(\.id))
        let localDeletedIDs = Set(tasks.filter { $0.deletedAt != nil }.map(\.id))
        let pulledDeletedIDs = Set(pulledDeletedTasks.map(\.id))
        let deletedTaskIDs = queuedDeletedIDs.union(localDeletedIDs).union(pulledDeletedIDs)
        let localVisibleTasks = tasks.filter { $0.deletedAt == nil }
        let visibleTasks = mergeTasksForDisplay(pulledVisibleTasks, localVisibleTasks)
        return visibleTasks.filter { !deletedTaskIDs.contains($0.id) && $0.deletedAt == nil }
    }

    private var deletedTasks: [TaskItem] {
        let queuedDeletes = PendingDeleteQueue.load().map { $0.toTaskItem() }
        let localDeletedTasks = tasks.filter { $0.deletedAt != nil }
        let baseDeletedTasks = mergeTasksForDisplay(localDeletedTasks, pulledDeletedTasks)
        return mergeTasksForDisplay(baseDeletedTasks, queuedDeletes)
    }

    private var conflictTasks: [TaskItem] {
        let localConflicts = tasks.filter { $0.syncStatus == .conflict }
        let queuedConflicts = PendingConflictQueue.load().map { $0.toTaskItem() }
        return sortTasks(mergeTasksForDisplay(queuedConflicts, localConflicts), by: .deadline)
    }

    private var boardTasks: [TaskItem] {
        let filtered = activeTasks
            .filter { boardPeriod.contains($0, relativeTo: selectedDate) }
            .filter { searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || taskMatchesSearch($0) }
        return sorted(filtered)
    }

    private var todoTasks: [TaskItem] {
        sorted(activeTasks.filter { $0.status != .done })
    }

    private func taskMatchesSearch(_ task: TaskItem) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        return task.title.localizedCaseInsensitiveContains(query)
            || task.module.localizedCaseInsensitiveContains(query)
            || task.owner.localizedCaseInsensitiveContains(query)
            || task.note.localizedCaseInsensitiveContains(query)
    }

    private func sorted(_ source: [TaskItem]) -> [TaskItem] {
        sortTasks(source, by: sortMode)
    }

    private func openNewTask() {
        editorRoute = .new(UUID())
    }

    private func openEditTask(_ task: TaskItem) {
        editorRoute = .edit(task)
    }

    private func openTaskDetail(_ task: TaskItem) {
        detailTask = task
    }

    private func handleSavedTask(_ task: TaskItem, isNew: Bool) {
        PendingUpdateQueue.upsert(PendingUpdateSnapshot(task: task))
        let pendingCount = pendingPushCount(in: modelContext)
        if isNew {
            selectedTab = .board
            boardPeriod = .all
            selectedDate = task.dueDate
            searchText = ""
            syncMessage = "已添加任务：\(task.title)，待推送 \(pendingCount) 项"
        } else {
            syncMessage = "已更新任务：\(task.title)，待推送 \(pendingCount) 项"
        }
        pulledVisibleTasks = mergeTasksForDisplay(pulledVisibleTasks, [task])
        savePulledTaskCache()
        refreshDeadlineReminders()
    }

    private func handleScan(_ code: String) {
        Task {
            do {
                let result = try await PairingService().verifyPairing(from: code)
                let previousServerURL = UserDefaults.standard.string(forKey: "seqra.serverURL")
                UserDefaults.standard.set(result.serverURL, forKey: "seqra.serverURL")
                UserDefaults.standard.set(result.deviceId, forKey: "seqra.deviceId")
                await MainActor.run {
                    if previousServerURL != result.serverURL {
                        pulledVisibleTasks = []
                        pulledDeletedTasks = []
                        _ = restorePulledTaskCache(serverURL: result.serverURL)
                    }
                    pairingSuccess = true
                    pairingMessage = "已连接到电脑端 Seqra\n服务器: \(result.serverURL)"
                    isPaired = true
                    syncMessage = "已完成配对。"
                }
            } catch {
                await MainActor.run {
                    pairingSuccess = false
                    pairingMessage = error.localizedDescription
                }
            }
        }
    }

    private func pullFromDesktop() {
        isPulling = true
        syncMessage = nil
        Task {
            do {
                let remoteTasks = try await SyncService().fetchTasks()
                await MainActor.run {
                    let report = SyncService().replaceLocalTasksFromDesktop(remoteTasks, into: modelContext)
                    pulledVisibleTasks = remoteTasks.filter { $0.deletedAt == nil }
                    pulledDeletedTasks = remoteTasks.filter { $0.deletedAt != nil }
                    savePulledTaskCache()
                    NotificationScheduler.refreshDeadlineRemindersIfNeeded(for: remoteTasks)
                    isPulling = false
                    let visibleCount = remoteTasks.filter { $0.deletedAt == nil }.count
                    let placementCount = DailyPlacementStore.shared.loadAll().count
                    syncMessage = "拉取 \(visibleCount) 项任务，今日 \(placementCount) 项，本机显示 \(report.visibleLocal) 项"
                }
            } catch {
                await MainActor.run {
                    isPulling = false
                    syncMessage = error.localizedDescription
                    isDesktopConnected = false
                }
            }
        }
    }

    private func checkDesktopConnection() {
        Task {
            let connected = await SyncService().checkDesktopHealth()
            await MainActor.run { isDesktopConnected = connected }
        }
    }

    private func pushToDesktop() {
        pushLocalChangesToDesktop()
    }

    private func checkDesktopConflicts() {
        guard isPaired, !isCheckingConflicts else { return }
        isCheckingConflicts = true

        Task {
            do {
                let remoteTasks = try await SyncService().fetchTasks()
                await MainActor.run {
                    let report = applyDesktopConflictPreflight(remoteTasks)
                    pulledVisibleTasks = mergeTasksForDisplay(pulledVisibleTasks, remoteTasks.filter { $0.deletedAt == nil })
                    pulledDeletedTasks = mergeTasksForDisplay(pulledDeletedTasks, remoteTasks.filter { $0.deletedAt != nil })
                    savePulledTaskCache()
                    isCheckingConflicts = false

                    if report.conflicts > 0 {
                        syncMessage = "发现 \(report.conflicts) 项同步冲突，可在同步冲突中处理"
                    } else if report.snapshotsBackfilled > 0 {
                        syncMessage = "已补齐 \(report.snapshotsBackfilled) 项冲突对比数据"
                    }
                }
            } catch {
                await MainActor.run {
                    isCheckingConflicts = false
                }
            }
        }
    }

    private func pushLocalChangesToDesktop(successPrefix: String? = nil) {
        isPushing = true
        syncMessage = successPrefix.map { "\($0)，正在同步到电脑..." }
        Task {
            do {
                let descriptor = FetchDescriptor<TaskItem>()
                let localTasks = (try? modelContext.fetch(descriptor)) ?? []
                let queuedDeletes = PendingDeleteQueue.load().map { $0.toTaskItem() }
                let queuedUpdates = PendingUpdateQueue.load().map { $0.toTaskItem() }
                let tasksToPush = mergeTasksForPush(localTasks, queuedDeletes, queuedUpdates)
                let pendingTaskCount = SyncService.pendingTasks(from: tasksToPush).count
                let service = SyncService()
                let result = try await service.pushTasks(tasksToPush)
                let placementFlushed = try await service.flushPendingDailyMutations()
                let remoteTasksForConflicts = result.rejected.contains(where: isRejectedConflict)
                    ? ((try? await service.fetchTasks()) ?? [])
                    : []
                await MainActor.run {
                    recordRejectedConflicts(result, queuedUpdates: queuedUpdates, remoteTasks: remoteTasksForConflicts)
                    materializeRejectedPushTasks(result, queuedUpdates: queuedUpdates)
                    service.applyPushResult(result, to: modelContext)
                    applyAcceptedPushTasksToPulledCache(result)
                    PendingDeleteQueue.remove(ids: result.accepted.map(\.id))
                    PendingConflictQueue.remove(ids: result.accepted.map(\.id))
                    PendingUpdateQueue.remove(ids: result.accepted.map(\.id) + result.rejected.map(\.id))
                    pulledVisibleTasks.removeAll { task in
                        result.rejected.contains { $0.id == task.id.uuidString }
                    }
                    pulledDeletedTasks.removeAll { task in
                        result.rejected.contains { $0.id == task.id.uuidString }
                    }
                    savePulledTaskCache()
                    isPushing = false
                    if let successPrefix, result.rejected.isEmpty, pendingTaskCount > 0 {
                        syncMessage = "\(successPrefix)，\(result.accepted.count) 项任务已同步到电脑"
                    } else if let successPrefix, !result.rejected.isEmpty {
                        syncMessage = "\(successPrefix)，\(result.accepted.count) 项成功，\(result.rejected.count) 项仍冲突"
                    } else if !result.rejected.isEmpty {
                        syncMessage = "待推送 \(pendingTaskCount) 项任务，\(result.accepted.count) 项成功，\(result.rejected.count) 项冲突"
                    } else if pendingTaskCount == 0 && placementFlushed > 0 {
                        syncMessage = "今日任务已同步 \(placementFlushed) 项变更"
                    } else if pendingTaskCount > 0 && placementFlushed > 0 {
                        syncMessage = "已同步 \(result.accepted.count) 项任务、今日 \(placementFlushed) 项变更"
                    } else if pendingTaskCount == 0 && placementFlushed == 0 {
                        syncMessage = "没有待推送变更"
                    } else {
                        syncMessage = "已同步 \(result.accepted.count) 项任务"
                    }
                    refreshDeadlineReminders()
                }
            } catch {
                await MainActor.run {
                    isPushing = false
                    syncMessage = error.localizedDescription
                    isDesktopConnected = false
                }
            }
        }
    }

    private func refreshConflictSnapshots() {
        guard isPaired else { return }

        Task {
            do {
                let remoteTasks = try await SyncService().fetchTasks()
                await MainActor.run {
                    _ = applyDesktopConflictPreflight(remoteTasks)
                }
            } catch {
                // Conflict page keeps the existing snapshot state when desktop is offline.
            }
        }
    }

    private func markDeleted(_ task: TaskItem) {
        let deletedTask = markTaskDeletedForPush(task, in: modelContext)
        PendingUpdateQueue.remove(ids: [deletedTask.id.uuidString])
        PendingDeleteQueue.upsert(PendingDeleteTombstone(task: deletedTask))
        NotificationScheduler.cancelDeadlineReminder(for: task.id)
        pulledVisibleTasks.removeAll { $0.id == task.id }
        pulledDeletedTasks.removeAll { $0.id == task.id }
        pulledDeletedTasks.append(deletedTask)
        savePulledTaskCache()
        refreshDeadlineReminders()
        syncMessage = "已移入回收站，待推送 \(pendingPushCount(in: modelContext)) 项"
    }

    private func restoreDeleted(_ task: TaskItem) {
        let restoredTask = restoreTaskForPush(task, in: modelContext)
        PendingDeleteQueue.remove(ids: [task.id.uuidString])
        PendingUpdateQueue.upsert(PendingUpdateSnapshot(task: restoredTask))
        pulledDeletedTasks.removeAll { $0.id == task.id }
        pulledVisibleTasks = mergeTasksForDisplay(pulledVisibleTasks, [restoredTask])
        savePulledTaskCache()
        refreshDeadlineReminders()
        syncMessage = "已恢复任务，待推送 \(pendingPushCount(in: modelContext)) 项"
    }

    private func keepLocalConflicts(_ tasks: [TaskItem]) {
        guard !tasks.isEmpty else { return }
        let conflictIDs = tasks.map { $0.id.uuidString }
        PendingConflictQueue.remove(ids: conflictIDs)
        let now = Date()
        for task in tasks {
            let target = materializedTask(for: task)
            target.syncStatus = .pendingUpdate
            target.lastModifiedBy = "ios"
            target.lastSyncedAt = nil
            target.updatedAt = now
            target.conflictRemoteSnapshotJSON = nil
            if target !== task {
                task.syncStatus = .pendingUpdate
                task.lastModifiedBy = "ios"
                task.lastSyncedAt = nil
                task.updatedAt = now
                task.conflictRemoteSnapshotJSON = nil
            }
            PendingUpdateQueue.upsert(PendingUpdateSnapshot(task: target))
        }
        try? modelContext.save()
        refreshDeadlineReminders()
        let prefix = tasks.count == 1 ? "已保留手机版本" : "已保留 \(tasks.count) 项手机版本"
        pushLocalChangesToDesktop(successPrefix: prefix)
    }

    private func useDesktopConflicts(_ tasks: [TaskItem]) {
        guard !tasks.isEmpty else { return }
        let conflictIDs = tasks.map { $0.id.uuidString }
        isPulling = true
        syncMessage = nil
        Task {
            do {
                let remoteTasks = try await SyncService().fetchTasks()
                await MainActor.run {
                    defer { isPulling = false }
                    var remoteMap: [UUID: TaskItem] = [:]
                    for remoteTask in remoteTasks {
                        remoteMap[remoteTask.id] = remoteTask
                    }
                    var appliedCount = 0
                    var missingCount = 0
                    for task in tasks {
                        guard let remoteTask = remoteMap[task.id] else {
                            missingCount += 1
                            continue
                        }
                        materializedTask(for: task).apply(remoteTask, syncedAt: Date())
                        appliedCount += 1
                    }
                    pulledVisibleTasks = remoteTasks.filter { $0.deletedAt == nil }
                    pulledDeletedTasks = remoteTasks.filter { $0.deletedAt != nil }
                    savePulledTaskCache()
                    PendingConflictQueue.remove(ids: conflictIDs)
                    try? modelContext.save()
                    NotificationScheduler.refreshDeadlineRemindersIfNeeded(for: remoteTasks)
                    if missingCount > 0 {
                        syncMessage = "已保留 \(appliedCount) 项电脑版本，\(missingCount) 项未在电脑端找到"
                    } else if appliedCount == 1, let title = tasks.first?.title {
                        syncMessage = "已保留电脑版本：\(title)"
                    } else {
                        syncMessage = "已保留 \(appliedCount) 项电脑版本"
                    }
                }
            } catch {
                await MainActor.run {
                    isPulling = false
                    syncMessage = error.localizedDescription
                    isDesktopConnected = false
                }
            }
        }
    }

    private func applyDetailUpdate(_ task: TaskItem, status: TaskStatus, note: String) {
        let updatedTask = markTaskQuickEditForPush(task, status: status, note: note, in: modelContext)
        PendingUpdateQueue.upsert(PendingUpdateSnapshot(task: updatedTask))
        pulledVisibleTasks = mergeTasksForDisplay(pulledVisibleTasks, [updatedTask])
        savePulledTaskCache()
        if status == .done {
            NotificationScheduler.cancelDeadlineReminder(for: task.id)
        } else {
            refreshDeadlineReminders()
        }
        syncMessage = "已应用调整：\(updatedTask.title)，待推送 \(pendingPushCount(in: modelContext)) 项"
    }

    private func refreshDeadlineReminders() {
        let descriptor = FetchDescriptor<TaskItem>()
        let localTasks = (try? modelContext.fetch(descriptor)) ?? tasks
        NotificationScheduler.refreshDeadlineRemindersIfNeeded(for: localTasks)
    }

    private func hydrateFromDesktopOnLaunchIfNeeded() {
        guard isPaired, pulledVisibleTasks.isEmpty, pulledDeletedTasks.isEmpty else { return }

        Task {
            do {
                let remoteTasks = try await SyncService().fetchTasks()
                await MainActor.run {
                    pulledVisibleTasks = remoteTasks.filter { $0.deletedAt == nil }
                    pulledDeletedTasks = remoteTasks.filter { $0.deletedAt != nil }
                    savePulledTaskCache()
                    NotificationScheduler.refreshDeadlineRemindersIfNeeded(for: remoteTasks)
                }
            } catch {
                // Keep launch quiet; manual pull/settings still surfaces connection errors.
            }
        }
    }

    @discardableResult
    private func restorePulledTaskCache(serverURL: String? = UserDefaults.standard.string(forKey: "seqra.serverURL")) -> Bool {
        let cached = PulledTaskCache.load(serverURL: serverURL)
        if !cached.visible.isEmpty {
            pulledVisibleTasks = mergeTasksForDisplay(pulledVisibleTasks, cached.visible.map { $0.toTaskItem() })
        }
        if !cached.deleted.isEmpty {
            pulledDeletedTasks = mergeTasksForDisplay(pulledDeletedTasks, cached.deleted.map { $0.toTaskItem() })
        }
        return !cached.visible.isEmpty || !cached.deleted.isEmpty
    }

    private func savePulledTaskCache() {
        PulledTaskCache.save(visible: pulledVisibleTasks, deleted: pulledDeletedTasks)
    }

    private func applyAcceptedPushTasksToPulledCache(_ result: SyncPushResponseDTO) {
        let acceptedDeletedTasks = result.accepted.compactMap { item -> TaskItem? in
            guard item.status?.lowercased() == "deleted" || item.task?.deleted_at != nil else { return nil }
            return item.task?.toTaskItem()
        }
        let acceptedDeletedIDs = Set(
            result.accepted.compactMap { item -> UUID? in
                guard item.status?.lowercased() == "deleted" || item.task?.deleted_at != nil else { return nil }
                return UUID(uuidString: item.id)
            }
        )
        guard !acceptedDeletedIDs.isEmpty else { return }

        pulledVisibleTasks.removeAll { acceptedDeletedIDs.contains($0.id) }
        pulledDeletedTasks.removeAll { acceptedDeletedIDs.contains($0.id) }
        pulledDeletedTasks = mergeTasksForDisplay(pulledDeletedTasks, acceptedDeletedTasks)
    }

    private func materializeRejectedPushTasks(_ result: SyncPushResponseDTO, queuedUpdates: [TaskItem]) {
        let rejectedConflictIDs = Set(result.rejected.filter(isRejectedConflict).map(\.id))
        guard !rejectedConflictIDs.isEmpty else { return }

        let descriptor = FetchDescriptor<TaskItem>()
        let localTasks = (try? modelContext.fetch(descriptor)) ?? []
        let localIDs = Set(localTasks.map { $0.id.uuidString })

        for queuedTask in queuedUpdates where rejectedConflictIDs.contains(queuedTask.id.uuidString) && !localIDs.contains(queuedTask.id.uuidString) {
            let copy = TaskItem(
                id: queuedTask.id,
                title: queuedTask.title,
                module: queuedTask.module,
                owner: queuedTask.owner,
                priority: queuedTask.priority,
                status: queuedTask.status,
                noteColorRaw: queuedTask.noteColorRaw,
                note: queuedTask.note,
                startDate: queuedTask.startDate,
                dueDate: queuedTask.dueDate,
                createdAt: queuedTask.createdAt,
                updatedAt: queuedTask.updatedAt,
                deletedAt: queuedTask.deletedAt,
                sortOrder: queuedTask.sortOrder,
                version: queuedTask.version,
                syncStatus: queuedTask.syncStatus,
                lastModifiedBy: queuedTask.lastModifiedBy,
                lastSyncedAt: queuedTask.lastSyncedAt,
                conflictRemoteSnapshotJSON: queuedTask.conflictRemoteSnapshotJSON
            )
            modelContext.insert(copy)
        }
        try? modelContext.save()
    }

    private func applyDesktopConflictPreflight(_ remoteTasks: [TaskItem]) -> ConflictPreflightReport {
        let descriptor = FetchDescriptor<TaskItem>()
        let localTasks = (try? modelContext.fetch(descriptor)) ?? []
        let queuedDeletes = PendingDeleteQueue.load().map { $0.toTaskItem() }
        let queuedUpdates = PendingUpdateQueue.load().map { $0.toTaskItem() }
        let remoteByID = taskDictionary(from: remoteTasks, key: { $0.id })
        let remoteDupLog = Dictionary(grouping: remoteTasks, by: { $0.id }).filter { $0.value.count > 1 }
        if !remoteDupLog.isEmpty {
            print("⚠️ [ConflictPreflight] duplicate remote task ids:", remoteDupLog.mapValues { $0.count })
        }
        let pushCandidates = mergeTasksForPush(localTasks, queuedDeletes, queuedUpdates)

        var report = ConflictPreflightReport()

        for task in localTasks where task.syncStatus == .conflict && task.conflictRemoteSnapshot == nil {
            guard let remote = remoteByID[task.id] else { continue }
            task.conflictRemoteSnapshot = TaskConflictSnapshot(task: remote)
            PendingConflictQueue.upsert(PendingUpdateSnapshot(task: task))
            report.snapshotsBackfilled += 1
        }

        for task in pushCandidates {
            guard task.syncStatus != .pendingCreate,
                  task.syncStatus != .synced,
                  let remote = remoteByID[task.id],
                  shouldMarkConflict(local: task, remote: remote) else {
                continue
            }

            let target = materializedTask(for: task)
            target.syncStatus = .conflict
            target.conflictRemoteSnapshot = TaskConflictSnapshot(task: remote)
            if target !== task {
                task.syncStatus = .conflict
                task.conflictRemoteSnapshot = TaskConflictSnapshot(task: remote)
            }
            PendingUpdateQueue.remove(ids: [task.id.uuidString])
            PendingConflictQueue.upsert(PendingUpdateSnapshot(task: target))
            report.conflicts += 1
        }

        if report.conflicts > 0 || report.snapshotsBackfilled > 0 {
            try? modelContext.save()
        }

        return report
    }

    private func shouldMarkConflict(local: TaskItem, remote: TaskItem) -> Bool {
        if local.syncStatus == .conflict {
            return true
        }
        if local.syncStatus == .pendingCreate {
            return false
        }
        if remote.version >= local.version && !tasksHaveSameSyncContent(local, remote) {
            return true
        }
        if let lastSyncedAt = local.lastSyncedAt, remote.updatedAt > lastSyncedAt && !tasksHaveSameSyncContent(local, remote) {
            return true
        }
        return false
    }

    private func tasksHaveSameSyncContent(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool {
        lhs.title == rhs.title
            && lhs.module == rhs.module
            && lhs.owner == rhs.owner
            && lhs.priorityRaw == rhs.priorityRaw
            && lhs.statusRaw == rhs.statusRaw
            && lhs.note == rhs.note
            && plannerCalendar.isDate(lhs.startDate, inSameDayAs: rhs.startDate)
            && plannerCalendar.isDate(lhs.dueDate, inSameDayAs: rhs.dueDate)
            && lhs.deletedAt == rhs.deletedAt
    }

    private func materializedTask(for task: TaskItem) -> TaskItem {
        let descriptor = FetchDescriptor<TaskItem>()
        if let localTask = ((try? modelContext.fetch(descriptor)) ?? []).first(where: { $0.id == task.id }) {
            return localTask
        }

        let copy = TaskItem(
            id: task.id,
            title: task.title,
            module: task.module,
            owner: task.owner,
            priority: task.priority,
            status: task.status,
            noteColorRaw: task.noteColorRaw,
            note: task.note,
            startDate: task.startDate,
            dueDate: task.dueDate,
            createdAt: task.createdAt,
            updatedAt: task.updatedAt,
            deletedAt: task.deletedAt,
            sortOrder: task.sortOrder,
            version: task.version,
            syncStatus: task.syncStatus,
            lastModifiedBy: task.lastModifiedBy,
            lastSyncedAt: task.lastSyncedAt,
            conflictRemoteSnapshotJSON: task.conflictRemoteSnapshotJSON
        )
        modelContext.insert(copy)
        return copy
    }

    private func recordRejectedConflicts(_ result: SyncPushResponseDTO, queuedUpdates: [TaskItem], remoteTasks: [TaskItem] = []) {
        let rejectedConflicts = result.rejected.filter(isRejectedConflict)
        guard !rejectedConflicts.isEmpty else { return }

        let descriptor = FetchDescriptor<TaskItem>()
        let localTasks = (try? modelContext.fetch(descriptor)) ?? []
        let localByID = taskDictionary(from: localTasks, key: { $0.id.uuidString })
        let queuedByID = taskDictionary(from: queuedUpdates, key: { $0.id.uuidString })
        let remoteByID = taskDictionary(from: remoteTasks, key: { $0.id.uuidString })
        let remoteDupLog2 = Dictionary(grouping: remoteTasks, by: { $0.id }).filter { $0.value.count > 1 }
        if !remoteDupLog2.isEmpty {
            print("⚠️ [RecordRejected] duplicate remote task ids:", remoteDupLog2.mapValues { $0.count })
        }

        for item in rejectedConflicts {
            guard let source = queuedByID[item.id] ?? localByID[item.id] else { continue }
            if let serverTask = item.task?.toTaskItem() ?? remoteByID[item.id] {
                source.conflictRemoteSnapshot = TaskConflictSnapshot(task: serverTask)
            }
            source.syncStatus = .conflict
            if let serverVersion = item.serverVersion {
                source.version = serverVersion
            }
            PendingConflictQueue.upsert(PendingUpdateSnapshot(task: source))
        }
    }
}

// MARK: - Screens

private struct BoardScreen: View {
    let tasks: [TaskItem]
    let activeTasks: [TaskItem]
    @Binding var selectedDate: Date
    @Binding var period: BoardPeriod
    @Binding var sortMode: SortMode
    @Binding var searchText: String
    let onAdd: () -> Void
    let onOpen: (TaskItem) -> Void
    let onEdit: (TaskItem) -> Void
    let onDelete: (TaskItem) -> Void
    @State private var openSwipeId: String?
    @State private var showSearchPrompt = false
    @State private var completionFilter: BoardCompletionFilter = .unfinished

    private var visibleTasks: [TaskItem] {
        tasks.filter { completionFilter.includes($0) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 10) {
                    boardHeader
                    periodPicker
                }
                .frame(height: 108, alignment: .top)
                .padding(.top, 14)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("周期任务")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SeqraIOSPalette.secondaryText)
                            Spacer()
                            CompactOptionPopover(
                                options: BoardCompletionFilter.allCases.map(\.title),
                                onSelect: { title in
                                    if let filter = BoardCompletionFilter.allCases.first(where: { $0.title == title }) {
                                        completionFilter = filter
                                    }
                                }
                            ) {
                                HStack(spacing: 5) {
                                    Text(completionFilter.title)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 9, weight: .bold))
                                }
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(SeqraIOSPalette.blue)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(SeqraIOSPalette.blue.opacity(0.11), in: Capsule())
                            }
                        }
                        .padding(.horizontal, 24)

                        if visibleTasks.isEmpty {
                            EmptyPanel(title: "这个周期暂无任务", systemImage: "calendar.badge.checkmark")
                                .padding(.horizontal, 20)
                        } else {
                            ForEach(visibleTasks) { task in
                                SwipeActionRow(
                                    id: task.id.uuidString,
                                    actionTitle: "删除",
                                    actionSystemImage: "trash",
                                    openSwipeId: $openSwipeId,
                                    onAction: { onDelete(task) },
                                    onTapContent: { SeqraHaptics.selection(); onOpen(task) }
                                ) {
                                    TaskCard(task: task, density: .board)
                                }
                                .padding(.horizontal, 20)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                    }
                    .padding(.bottom, 18)
                }
                .background(Color.clear)
                .animation(seqraListAnimation, value: taskListAnimationTokens(visibleTasks))
            }
            .background(Color.clear)
            .alert("搜索任务", isPresented: $showSearchPrompt) {
                TextField("任务、模块、负责人", text: $searchText)
                Button("清除") { searchText = "" }
                Button("完成", role: .cancel) {}
            }
        }
    }

    private var boardHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("任务看板")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(SeqraIOSPalette.text)
                Text(period.subtitle(relativeTo: selectedDate))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SeqraIOSPalette.secondaryText)
            }

            Spacer()

            Button {
                showSearchPrompt = true
            } label: {
                CircleIconButton(systemName: "magnifyingglass")
            }
            .buttonStyle(.plain)

            CompactOptionPopover(
                options: SortMode.allCases.map(\.title),
                onSelect: { title in
                    if let mode = SortMode.allCases.first(where: { $0.title == title }) {
                        sortMode = mode
                    }
                }
            ) {
                CircleIconButton(systemName: "arrow.up.arrow.down")
            }

            Button(action: onAdd) {
                CircleIconButton(systemName: "plus")
            }
            .buttonStyle(.plain)
        }
    }

    private var periodPicker: some View {
        PeriodSegmentedControl(selection: $period)
    }

}

private struct TodoScreen: View {
    let tasks: [TaskItem]
    let onOpen: (TaskItem) -> Void
    let onEdit: (TaskItem) -> Void
    let onDelete: (TaskItem) -> Void
    @State private var openSwipeId: String?
    @State private var statusFilter: TodoFilter = .all
    @State private var searchText = ""
    @State private var sortMode: SortMode = .deadline
    @State private var showSearchPrompt = false

    private var filteredTasks: [TaskItem] {
        sortTasks(
            tasks.filter { statusFilter.includes($0) }
            .filter {
                searchText.isEmpty
                || $0.title.localizedCaseInsensitiveContains(searchText)
                || $0.module.localizedCaseInsensitiveContains(searchText)
                || $0.owner.localizedCaseInsensitiveContains(searchText)
            },
            by: sortMode
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 10) {
                    header
                    filterPicker
                }
                .frame(height: 108, alignment: .top)
                .padding(.top, 14)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(DeadlineGroup.groups(for: filteredTasks)) { group in
                            DeadlineHeader(title: group.title, count: group.tasks.count, tone: group.tone)
                                .padding(.horizontal, 24)

                            ForEach(group.tasks) { task in
                                SwipeActionRow(
                                    id: task.id.uuidString,
                                    actionTitle: "删除",
                                    actionSystemImage: "trash",
                                    openSwipeId: $openSwipeId,
                                    onAction: { onDelete(task) },
                                    onTapContent: { SeqraHaptics.selection(); onOpen(task) }
                                ) {
                                    TaskCard(task: task, density: .todo)
                                }
                                .padding(.horizontal, 20)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                    }
                    .padding(.bottom, 18)
                }
                .background(Color.clear)
                .animation(seqraListAnimation, value: taskListAnimationTokens(filteredTasks))
            }
            .background(Color.clear)
            .alert("搜索待办", isPresented: $showSearchPrompt) {
                TextField("任务、模块、负责人", text: $searchText)
                Button("清除") { searchText = "" }
                Button("完成", role: .cancel) {}
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("待办")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(SeqraIOSPalette.text)
                Text("按 deadline 自动分组，先处理最紧的任务")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SeqraIOSPalette.secondaryText)
            }
            Spacer()
            Button {
                showSearchPrompt = true
            } label: {
                CircleIconButton(systemName: "magnifyingglass")
            }
            .buttonStyle(.plain)

            CompactOptionPopover(
                options: SortMode.allCases.map(\.title),
                onSelect: { title in
                    if let mode = SortMode.allCases.first(where: { $0.title == title }) {
                        sortMode = mode
                    }
                }
            ) {
                CircleIconButton(systemName: "arrow.up.arrow.down")
            }
        }
    }

    private var filterPicker: some View {
        TodoFilterSegmentedControl(selection: $statusFilter)
    }
}

private struct SettingsScreen: View {
    enum Route: Hashable, Identifiable {
        case conflicts
        case recycleBin
        case notifications
        case about
        var id: Self { self }
    }

    let isPaired: Bool
    let isDesktopConnected: Bool
    let isPulling: Bool
    let isPushing: Bool
    let isCheckingConflicts: Bool
    let syncMessage: String?
    let conflictTasks: [TaskItem]
    let allTasks: [TaskItem]
    let deletedTasks: [TaskItem]
    @Binding var colorSchemeChoice: ColorSchemeChoice
    let onPair: () -> Void
    let onCheckConflicts: () -> Void
    let onRefreshConflictSnapshots: () -> Void
    let onPull: () -> Void
    let onPush: () -> Void
    let onKeepLocalConflicts: ([TaskItem]) -> Void
    let onUseDesktopConflicts: ([TaskItem]) -> Void
    let onRestore: (TaskItem) -> Void
    let onDetailVisibilityChange: (Bool) -> Void
    @State private var route: Route?

    private var serverURL: String {
        UserDefaults.standard.string(forKey: "seqra.serverURL") ?? "未配对"
    }

    private var sectionRowInsets: EdgeInsets {
        EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)
    }

    private var deviceRowInsets: EdgeInsets {
        EdgeInsets(top: 16, leading: 8, bottom: 8, trailing: 8)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(SeqraIOSPalette.accentSoft)
                                    .frame(width: 58, height: 58)
                                Image(systemName: "desktopcomputer")
                                    .font(.system(size: 29, weight: .semibold))
                                    .foregroundStyle(SeqraIOSPalette.accentBright)
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text(isPaired ? "已配对电脑" : "尚未配对")
                                    .font(.headline.weight(.semibold))
                                Text(isPaired ? serverURL.replacingOccurrences(of: "http://", with: "") : "扫描桌面端二维码连接")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(SeqraIOSPalette.tertiaryText)
                            }

                            Spacer()

                            ConnectionPill(isPaired: isPaired, isConnected: isDesktopConnected)
                        }

                        if let syncMessage {
                            Text(syncMessage)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(syncMessage.contains("失败") || syncMessage.contains("错误") ? .red : SeqraIOSPalette.secondaryText)
                        }
                    }
                    .padding(18)
                    .settingsDeviceCard()
                    .listRowInsets(deviceRowInsets)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } header: {
                    Text("设置")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(SeqraIOSPalette.text)
                        .textCase(nil)
                        .padding(.top, 8)
                }

                Section {
                    SettingsSectionCard {
                        SettingsActionRow(systemName: "arrow.down.circle.fill", title: "拉取任务", subtitle: "从电脑拉取最新任务到手机", tint: SeqraIOSPalette.blue, isLoading: isPulling, actionTitle: "拉取", action: onPull)
                        SettingsSectionDivider()
                        SettingsActionRow(systemName: "arrow.up.circle.fill", title: "推送到电脑", subtitle: "将手机任务变更推送到电脑", tint: SeqraIOSPalette.green, isLoading: isPushing, actionTitle: "推送", action: onPush)
                        SettingsSectionDivider()
                        SettingsActionRow(systemName: "link.circle.fill", title: "配对电脑", subtitle: isPaired ? "重新扫描或更换配对电脑" : "连接桌面端同步服务", tint: SeqraIOSPalette.purple, isLoading: false, actionTitle: isPaired ? "更换" : "配对", action: onPair)
                    }
                    .listRowInsets(sectionRowInsets)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } header: {
                    SettingsSectionTitle("任务同步")
                }

                Section {
                    SettingsSectionCard {
                        SettingsNavigationRow(
                            systemName: "exclamationmark.triangle.fill",
                            title: "同步冲突",
                            detail: isCheckingConflicts ? "检查中" : (conflictTasks.isEmpty ? "无" : "\(conflictTasks.count) 项"),
                            tint: SeqraIOSPalette.orange,
                            onPillTap: { route = .conflicts }
                        )
                        SettingsSectionDivider()
                        SettingsNavigationRow(
                            systemName: "trash.circle.fill",
                            title: "回收站",
                            detail: deletedTasks.isEmpty ? "空" : "\(deletedTasks.count) 项",
                            tint: SeqraIOSPalette.red,
                            onPillTap: { route = .recycleBin }
                        )
                    }
                    .listRowInsets(sectionRowInsets)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } header: {
                    SettingsSectionTitle("数据")
                }

                Section {
                    SettingsSectionCard {
                        SettingsThemeRow(
                            systemName: "paintpalette.fill",
                            title: "外观设置",
                            tint: SeqraIOSPalette.blue,
                            colorSchemeChoice: $colorSchemeChoice
                        )
                        SettingsSectionDivider()
                        SettingsNavigationRow(systemName: "bell.badge.fill", title: "通知设置", detail: "本地提醒", tint: SeqraIOSPalette.orange, onPillTap: { route = .notifications })
                        SettingsSectionDivider()
                        SettingsNavigationRow(systemName: "info.circle.fill", title: "关于我们", detail: "序格", tint: SeqraIOSPalette.secondaryText, onPillTap: { route = .about })
                    }
                    .listRowInsets(sectionRowInsets)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } header: {
                    SettingsSectionTitle("通用")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .navigationDestination(item: $route) { destination in
                switch destination {
                case .conflicts:
                    ConflictResolutionScreen(
                        tasks: conflictTasks,
                        onKeepLocal: onKeepLocalConflicts,
                        onUseDesktop: onUseDesktopConflicts,
                        onRefreshSnapshots: onRefreshConflictSnapshots
                    )
                    .settingsDetailTabBarHidden(onDetailVisibilityChange)
                case .recycleBin:
                    RecycleBinScreen(tasks: deletedTasks, onRestore: onRestore)
                        .settingsDetailTabBarHidden(onDetailVisibilityChange)
                case .notifications:
                    NotificationSettingsScreen(tasks: allTasks)
                        .settingsDetailTabBarHidden(onDetailVisibilityChange)
                case .about:
                    AboutScreen()
                        .settingsDetailTabBarHidden(onDetailVisibilityChange)
                }
            }
            .task {
                onCheckConflicts()
            }
        }
    }
}

private extension View {
    func settingsDetailTabBarHidden(_ onChange: @escaping (Bool) -> Void) -> some View {
        self
            .onAppear { onChange(true) }
            .onDisappear { onChange(false) }
    }
}

private struct SettingsThemeRow: View {
    let systemName: String
    let title: String
    let tint: Color
    @Binding var colorSchemeChoice: ColorSchemeChoice

    var body: some View {
        HStack(spacing: 16) {
            SettingsIcon(systemName: systemName, tint: tint)
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(SeqraIOSPalette.text)
            Spacer()
            CompactOptionPopover(
                options: ColorSchemeChoice.allCases.map(\.title),
                onSelect: { title in
                    if let choice = ColorSchemeChoice.allCases.first(where: { $0.title == title }) {
                        colorSchemeChoice = choice
                    }
                }
            ) {
                SettingsDetailPill(text: colorSchemeChoice.title, systemName: "chevron.up.chevron.down")
            }
            .onChange(of: colorSchemeChoice) { _, newValue in
                newValue.save()
            }
        }
        .padding(.vertical, 12)
    }
}

private struct RecycleBinScreen: View {
    let tasks: [TaskItem]
    let onRestore: (TaskItem) -> Void

    var body: some View {
        List {
            if tasks.isEmpty {
                EmptyPanel(title: "回收站为空", systemImage: "trash")
                    .listRowInsets(EdgeInsets(top: 18, leading: 20, bottom: 18, trailing: 20))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                Section {
                    ForEach(tasks) { task in
                        TaskCard(task: task, density: .todo)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button { onRestore(task) } label: {
                                    Label("恢复", systemImage: "arrow.uturn.backward")
                                }
                                .tint(.green)
                            }
                            .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                } header: {
                    Text("已删除任务")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SeqraIOSPalette.secondaryText)
                        .textCase(nil)
                } footer: {
                    Text("恢复后会回到任务列表，并在下次推送时同步到电脑。")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(SeqraIOSPalette.secondaryText)
                }
            }
        }
        .navigationTitle("回收站")
        .navigationBarTitleDisplayMode(.inline)
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }
}

private struct ConflictResolutionScreen: View {
    let tasks: [TaskItem]
    let onKeepLocal: ([TaskItem]) -> Void
    let onUseDesktop: ([TaskItem]) -> Void
    let onRefreshSnapshots: () -> Void

    var body: some View {
        List {
            if tasks.isEmpty {
                EmptyPanel(title: "暂无同步冲突", systemImage: "checkmark.seal")
                    .listRowInsets(EdgeInsets(top: 18, leading: 20, bottom: 18, trailing: 20))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("发现 \(tasks.count) 项同步冲突")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(SeqraIOSPalette.text)
                        Text("逐条对比手机和电脑的差异，或直接批量选择保留哪一端。")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(SeqraIOSPalette.secondaryText)

                        HStack(spacing: 10) {
                            Button {
                                onUseDesktop(tasks)
                            } label: {
                                Label("保留电脑版本", systemImage: "desktopcomputer")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(ConflictActionButtonStyle(tint: SeqraIOSPalette.blue))

                            Button {
                                onKeepLocal(tasks)
                            } label: {
                                Label("保留手机版本", systemImage: "iphone")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(ConflictActionButtonStyle(tint: SeqraIOSPalette.green))
                        }
                    }
                    .padding(.vertical, 8)
                    .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                Section {
                    ForEach(tasks) { task in
                        VStack(alignment: .leading, spacing: 14) {
                            TaskCard(task: task, density: .todo)

                            ConflictDiffPanel(task: task)

                            HStack(spacing: 10) {
                                Button {
                                    onUseDesktop([task])
                                } label: {
                                    Label("保留电脑版本", systemImage: "desktopcomputer")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(ConflictActionButtonStyle(tint: SeqraIOSPalette.blue))

                                Button {
                                    onKeepLocal([task])
                                } label: {
                                    Label("保留手机版本", systemImage: "iphone")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(ConflictActionButtonStyle(tint: SeqraIOSPalette.green))
                            }
                        }
                        .padding(.vertical, 8)
                        .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                } header: {
                    Text("需要处理")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SeqraIOSPalette.secondaryText)
                        .textCase(nil)
                } footer: {
                    Text("保留手机版本后会自动同步到电脑；保留电脑版本会把本机这条任务恢复为电脑端内容。")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(SeqraIOSPalette.secondaryText)
                }
            }
        }
        .navigationTitle("同步冲突")
        .navigationBarTitleDisplayMode(.inline)
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.clear)
        .task {
            onRefreshSnapshots()
        }
    }
}

private struct ConflictDiffPanel: View {
    let task: TaskItem

    private var rows: [ConflictDiffRow] {
        conflictDiffRows(for: task)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.split.2x1")
                    .foregroundStyle(SeqraIOSPalette.orange)
                Text("差异对比")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SeqraIOSPalette.text)
                Spacer()
                Text("手机 / 电脑")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(SeqraIOSPalette.secondaryText)
            }

            if rows.isEmpty {
                Text(task.conflictRemoteSnapshot == nil ? "正在尝试从电脑补齐对比数据；如仍为空，请确认电脑端同步服务在线。" : "两端主要字段没有可见差异。")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SeqraIOSPalette.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 8) {
                    ForEach(rows) { row in
                        ConflictDiffRowView(row: row)
                    }
                }
            }
        }
        .padding(12)
        .background(SeqraIOSPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(SeqraIOSPalette.stroke.opacity(0.45), lineWidth: 1)
        )
    }
}

private struct ConflictDiffRowView: View {
    let row: ConflictDiffRow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(row.label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.secondaryText)

            HStack(alignment: .top, spacing: 8) {
                ConflictDiffValue(text: row.localValue, tint: SeqraIOSPalette.green, iconName: "iphone")
                ConflictDiffValue(text: row.remoteValue, tint: SeqraIOSPalette.blue, iconName: "desktopcomputer")
            }
        }
        .padding(.vertical, 2)
    }
}

private struct ConflictDiffValue: View {
    let text: String
    let tint: Color
    let iconName: String

    var body: some View {
        HStack(alignment: .top, spacing: 5) {
            Image(systemName: iconName)
                .font(.caption2.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 14)
            Text(text.isEmpty ? "空" : text)
                .font(.caption.weight(.medium))
                .foregroundStyle(SeqraIOSPalette.text)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct ConflictDiffRow: Identifiable {
    let id: String
    let label: String
    let localValue: String
    let remoteValue: String
}

private struct ConflictActionButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.vertical, 10)
            .background(tint.opacity(configuration.isPressed ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(tint.opacity(0.25), lineWidth: 1)
            )
    }
}

private struct NotificationSettingsScreen: View {
    let tasks: [TaskItem]

    @AppStorage("seqra.ios.notifySyncResult") private var notifySyncResult = true
    @AppStorage("seqra.ios.notifyDeadlineHint") private var notifyDeadlineHint = false
    @State private var authorizationText = "检查中"
    @State private var scheduledCount = 0
    @State private var statusMessage: String?
    @State private var isUpdatingDeadlineReminder = false

    var body: some View {
        Form {
            Section {
                Toggle("同步结果提示", isOn: $notifySyncResult)
                Toggle("截止日期提醒", isOn: deadlineReminderBinding)
                    .disabled(isUpdatingDeadlineReminder)
            } header: {
                Text("提醒")
            } footer: {
                Text("截止日期提醒会在任务截止当天上午 9 点提醒；如果今天 9 点已过，会在开启后约 1 分钟内提醒。")
            }

            Section("状态") {
                SettingsStaticRow(systemName: "bell.badge.fill", title: "系统授权", detail: authorizationText, tint: SeqraIOSPalette.orange)
                SettingsStaticRow(systemName: "calendar.badge.clock", title: "已排提醒", detail: "\(scheduledCount) 项", tint: SeqraIOSPalette.blue)
                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(SeqraIOSPalette.secondaryText)
                }
            }
        }
        .navigationTitle("通知设置")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.clear)
        .task {
            await refreshNotificationStatus()
        }
    }

    private var deadlineReminderBinding: Binding<Bool> {
        Binding(
            get: { notifyDeadlineHint },
            set: { enabled in
                applyDeadlineReminderSetting(enabled)
            }
        )
    }

    private func applyDeadlineReminderSetting(_ enabled: Bool) {
        notifyDeadlineHint = enabled
        isUpdatingDeadlineReminder = true
        statusMessage = enabled ? "正在请求通知授权..." : "正在取消截止提醒..."
        let snapshots = tasks.map(TaskNotificationSnapshot.init(task:))

        Task {
            let result = await NotificationScheduler.setDeadlineRemindersEnabled(enabled, snapshots: snapshots)
            await MainActor.run {
                notifyDeadlineHint = result.enabled
                scheduledCount = result.scheduledCount
                authorizationText = result.authorized ? "已允许" : (result.enabled ? "未知" : "未开启")
                statusMessage = result.enabled
                    ? "已为 \(result.scheduledCount) 项未完成任务排好截止提醒。"
                    : (enabled ? "未获得系统通知权限，已关闭截止提醒。" : "已取消所有截止提醒。")
                isUpdatingDeadlineReminder = false
            }
        }
    }

    private func refreshNotificationStatus() async {
        let status = await NotificationScheduler.authorizationStatus()
        let pendingRequests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        let deadlineCount = pendingRequests.filter { $0.identifier.hasPrefix("seqra.deadline.") }.count

        await MainActor.run {
            scheduledCount = deadlineCount
            switch status {
            case .authorized, .provisional, .ephemeral:
                authorizationText = "已允许"
            case .denied:
                authorizationText = "已拒绝"
            case .notDetermined:
                authorizationText = "未询问"
            @unknown default:
                authorizationText = "未知"
            }
        }
    }
}

private struct AboutScreen: View {
    private var appIcon: UIImage? {
        guard let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
              let primaryIcon = icons["CFBundlePrimaryIcon"] as? [String: Any],
              let iconFiles = primaryIcon["CFBundleIconFiles"] as? [String] else {
            return UIImage(named: "AppIcon")
        }
        return iconFiles.reversed().compactMap { UIImage(named: $0) }.first ?? UIImage(named: "AppIcon")
    }

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.4.1"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        if let build, !build.isEmpty, build != version {
            return "版本 \(version) (\(build))"
        }
        return "版本 \(version)"
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        if let appIcon {
                            Image(uiImage: appIcon)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 62, height: 62)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(SeqraIOSPalette.glassStroke, lineWidth: 1)
                                )
                                .shadow(color: SeqraIOSPalette.blue.opacity(0.08), radius: 8, x: 0, y: 4)
                        } else {
                            SettingsIcon(systemName: "square.grid.2x2.fill", tint: SeqraIOSPalette.blue)
                                .frame(width: 62, height: 62)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("序格")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(SeqraIOSPalette.text)
                            Text(versionText)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(SeqraIOSPalette.secondaryText)
                        }
                    }

                    Text("序格用于把任务排期、看板推进、截止日期和待办清单放在同一个本地优先工具里。你可以在电脑上规划工作，在手机上查看、编辑、提醒和同步变更。")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(SeqraIOSPalette.secondaryText)
                }
                .padding(.vertical, 8)
            }

            Section("能做什么") {
                SettingsStaticRow(systemName: "square.grid.2x2.fill", title: "看板排期", detail: "按日程推进", tint: SeqraIOSPalette.blue)
                SettingsStaticRow(systemName: "checklist", title: "待办管理", detail: "按截止日期整理", tint: SeqraIOSPalette.green)
                SettingsStaticRow(systemName: "bell.badge.fill", title: "本地提醒", detail: "截止当天通知", tint: SeqraIOSPalette.orange)
                SettingsStaticRow(systemName: "arrow.up.arrow.down.circle.fill", title: "局域网同步", detail: "电脑和手机互通", tint: SeqraIOSPalette.purple)
            }
        }
        .navigationTitle("关于我们")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.clear)
    }
}

// MARK: - Components

private struct LiquidFlatTabBar: View {
    @Binding var selectedTab: AppTab
    @Binding var isCollapsed: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var selectionNamespace
    private let tabs = AppTab.allCases

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            ZStack(alignment: .trailing) {
                expandedBar
                    .opacity(isCollapsed ? 0 : 1)
                    .offset(x: isCollapsed ? 68 : 0, y: 0)
                    .allowsHitTesting(!isCollapsed)

                if isCollapsed {
                    collapsedButton
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .animation(seqraTabBarAnimation, value: isCollapsed)
    }

    private var expandedBar: some View {
        ZStack(alignment: .leading) {
            tabSelectionBackground

            HStack(spacing: 0) {
                ForEach(tabs, id: \.self) { tab in
                    Button {
                        SeqraHaptics.selection()
                        selectedTab = tab
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 18, weight: .semibold))
                                .matchedGeometryEffect(
                                    id: "tab-icon-\(tab.rawValue)",
                                    in: selectionNamespace,
                                    isSource: !isCollapsed
                                )
                            Text(tab.title)
                                .font(.system(size: 10, weight: .semibold))
                                .opacity(isCollapsed ? 0 : 1)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .foregroundStyle(tabForeground(for: tab))
                    }
                    .buttonStyle(TabItemButtonStyle())
                }
            }
        }
        .padding(5)
        .background {
            RoundedRectangle(cornerRadius: 29)
                .fill(SeqraIOSPalette.tabBarBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 29)
                        .fill(colorScheme == .dark ? SeqraIOSPalette.glassOverlay : Color.white.opacity(0.42))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 29)
                        .stroke(SeqraIOSPalette.tabBarStroke, lineWidth: 1)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 29)
                        .stroke(colorScheme == .dark ? Color.clear : Color.white.opacity(0.85), lineWidth: 0.7)
                        .blendMode(.screen)
                )
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.10), radius: colorScheme == .dark ? 14 : 18, x: 0, y: colorScheme == .dark ? 6 : 8)
                .shadow(color: Color.white.opacity(colorScheme == .dark ? 0 : 0.65), radius: 4, x: 0, y: -1)
        }
    }

    private var tabSelectionBackground: some View {
        GeometryReader { proxy in
            let tabWidth = proxy.size.width / CGFloat(max(tabs.count, 1))
            let selectedIndex = tabs.firstIndex(of: selectedTab) ?? 0
            RoundedRectangle(cornerRadius: 23)
                .fill(selectionBackground)
                .frame(width: max(tabWidth - 12, 0), height: 46)
                .offset(x: CGFloat(selectedIndex) * tabWidth + 6)
                .shadow(color: Color(red: 0.23, green: 0.51, blue: 0.96).opacity(colorScheme == .dark ? 0 : 0.22), radius: 10, x: 0, y: 4)
                .animation(seqraSegmentAnimation, value: selectedIndex)
        }
        .frame(height: 46)
        .allowsHitTesting(false)
    }

    private var collapsedButton: some View {
        Button {
            SeqraHaptics.selection()
            withAnimation(seqraTabBarAnimation) {
                isCollapsed = false
            }
        } label: {
            Image(systemName: selectedTab.systemImage)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .matchedGeometryEffect(id: "tab-icon-\(selectedTab.rawValue)", in: selectionNamespace, isSource: isCollapsed)
                .frame(width: 54, height: 54)
                .background {
                    Circle()
                        .fill(SeqraIOSPalette.primaryButtonBackground)
                        .overlay(Circle().fill(SeqraIOSPalette.glassOverlay))
                        .overlay(Circle().stroke(SeqraIOSPalette.highlightStroke, lineWidth: 1))
                        .shadow(color: Color.black.opacity(0.24), radius: 12, x: 0, y: 5)
                }
        }
        .buttonStyle(TabItemButtonStyle())
    }

    private var selectionBackground: AnyShapeStyle {
        if colorScheme == .dark {
            return AnyShapeStyle(SeqraIOSPalette.primaryButtonBackground)
        }
        return AnyShapeStyle(SeqraIOSPalette.lightTabSelectedBackground)
    }

    private func tabForeground(for tab: AppTab) -> Color {
        selectedTab == tab ? .white : (colorScheme == .dark ? SeqraIOSPalette.tertiaryText : SeqraIOSPalette.tabBarInactive)
    }
}

private struct TabItemButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

private struct TaskCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(seqraQuickAnimation, value: configuration.isPressed)
    }
}

private struct CircleIconButton: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(SeqraIOSPalette.text)
            .frame(width: 42, height: 42)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(SeqraIOSPalette.controlSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(SeqraIOSPalette.stroke.opacity(0.8), lineWidth: 1)
                    )
            )
    }
}

private struct CompactOptionPopover<Label: View>: View {
    let options: [String]
    let onSelect: (String) -> Void
    @ViewBuilder let label: () -> Label
    @State private var isPresented = false

    private var menuWidth: CGFloat {
        compactOptionMenuWidth(for: options)
    }

    var body: some View {
        Button {
            SeqraHaptics.light()
            isPresented.toggle()
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isPresented, arrowEdge: .top) {
            VStack(spacing: 0) {
                ForEach(options, id: \.self) { option in
                    Button {
                        SeqraHaptics.selection()
                        onSelect(option)
                        isPresented = false
                    } label: {
                        Text(option)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(SeqraIOSPalette.text)
                            .lineLimit(1)
                            .multilineTextAlignment(.center)
                            .frame(width: menuWidth, height: 50)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 10)
            .frame(width: menuWidth)
            .background(SeqraIOSPalette.elevatedSurface)
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(SeqraIOSPalette.glassStroke, lineWidth: 1)
            )
            .presentationCompactAdaptation(.popover)
        }
    }
}

private struct PeriodSegmentedControl: View {
    @Binding var selection: BoardPeriod

    var body: some View {
        SlidingSegmentedControl(
            options: BoardPeriod.allCases,
            selection: $selection,
            title: \.shortTitle
        )
    }
}

private struct TodoFilterSegmentedControl: View {
    @Binding var selection: TodoFilter

    var body: some View {
        SlidingSegmentedControl(
            options: TodoFilter.allCases,
            selection: $selection,
            title: \.title
        )
    }
}

private struct SlidingSegmentedControl<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: KeyPath<Option, String>

    var body: some View {
        ZStack(alignment: .leading) {
            segmentedSelectionBackground

            HStack(spacing: 0) {
                ForEach(options, id: \.self) { option in
                    segment(option)
                }
            }
            .padding(seqraSelectionInset)
        }
        .frame(height: 48)
        .background(
            Capsule()
                .fill(SeqraIOSPalette.controlSurface)
                .overlay(Capsule().stroke(SeqraIOSPalette.glassStroke, lineWidth: 1))
        )
    }

    private var segmentedSelectionBackground: some View {
        GeometryReader { proxy in
            let count = max(options.count, 1)
            let segmentWidth = proxy.size.width / CGFloat(count)
            let selectedIndex = options.firstIndex(of: selection) ?? 0
            Capsule()
                .fill(SeqraIOSPalette.primaryButtonBackground)
                .frame(
                    width: max(segmentWidth - seqraSelectionInset * 2, 0),
                    height: max(proxy.size.height - seqraSelectionInset * 2, 0)
                )
                .offset(x: CGFloat(selectedIndex) * segmentWidth + seqraSelectionInset, y: seqraSelectionInset)
                .animation(seqraSegmentAnimation, value: selectedIndex)
        }
        .allowsHitTesting(false)
    }

    private func segment(_ option: Option) -> some View {
        let isSelected = selection == option
        return Button {
            SeqraHaptics.selection()
            selection = option
        } label: {
            Text(option[keyPath: title])
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isSelected ? .white : SeqraIOSPalette.secondaryText)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct TaskCard: View {
    let task: TaskItem
    let density: TaskCardDensity

    private var accent: Color { taskAccentColor(task) }
    private var priorityAccent: Color { priorityColor(task.priority) }
    private var wash: Color { taskNoteBackgroundColor(task) }
    private var cardHeight: CGFloat {
        switch density {
        case .board: return 132
        case .todo: return 124
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: density == .board ? 12 : 9) {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(priorityAccent)
                    .frame(width: 5)
                    .frame(maxHeight: .infinity)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        Text(task.title)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(SeqraIOSPalette.text)
                            .lineLimit(2)
                        Spacer(minLength: 8)
                        StatusPill(status: task.status)
                    }

                    metadata

                    if !task.note.isEmpty {
                        Text(task.note)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(SeqraIOSPalette.text.opacity(0.82))
                            .lineLimit(density == .board ? 2 : 1)
                            .fixedSize(horizontal: false, vertical: false)
                    }

                    Spacer(minLength: 0)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .frame(height: cardHeight)
        .clipped()
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(SeqraIOSPalette.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(wash.opacity(0.50))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(accent.opacity(0.32), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.18), radius: 10, x: 0, y: 5)
        }
    }

    private var metadata: some View {
        HStack(spacing: 5) {
            TaskMetadataItem(systemName: "folder.fill", text: task.module)
                .layoutPriority(1)
            Text("·")
                .foregroundStyle(SeqraIOSPalette.secondaryText.opacity(0.58))
            TaskMetadataItem(systemName: "person", text: task.owner)
                .layoutPriority(2)
            Text("·")
                .foregroundStyle(SeqraIOSPalette.secondaryText.opacity(0.58))
            TaskMetadataItem(systemName: "calendar", text: compactTaskCardDateFormatter.string(from: task.dueDate), keepsTextVisible: true)
                .layoutPriority(3)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(SeqraIOSPalette.secondaryText)
        .lineLimit(1)
    }
}

private struct TaskMetadataItem: View {
    let systemName: String
    let text: String
    var keepsTextVisible = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: systemName)
                .font(.caption2.weight(.semibold))
                .imageScale(.medium)
                .frame(width: 12)
            Text(text)
                .lineLimit(1)
                .truncationMode(.tail)
                .fixedSize(horizontal: keepsTextVisible, vertical: false)
        }
        .fixedSize(horizontal: keepsTextVisible, vertical: false)
    }
}

private struct TaskDetailView: View {
    let task: TaskItem
    let onEdit: () -> Void
    let onApply: (TaskStatus, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draftStatus: TaskStatus
    @State private var draftNote: String
    @State private var didApply = false

    init(task: TaskItem, onEdit: @escaping () -> Void, onApply: @escaping (TaskStatus, String) -> Void) {
        self.task = task
        self.onEdit = onEdit
        self.onApply = onApply
        _draftStatus = State(initialValue: task.status)
        _draftNote = State(initialValue: task.note)
    }

    private var hasDraftChanges: Bool {
        draftStatus != task.status || draftNote.trimmingCharacters(in: .whitespacesAndNewlines) != task.note
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    detailHero
                    detailGrid
                    quickStatusBlock
                    noteBlock
                    actionBar
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 34)
            }
            .background(appScreenBackground)
            .navigationTitle("任务详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .overlay(alignment: .bottom) {
                if didApply {
                    DetailAppliedToast()
                        .padding(.bottom, 18)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(seqraQuickAnimation, value: didApply)
        }
    }

    private var detailHero: some View {
        HStack(alignment: .top, spacing: 14) {
            RoundedRectangle(cornerRadius: 4)
                .fill(taskAccentColor(task))
                .frame(width: 6)
                .frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Text(task.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(SeqraIOSPalette.text)
                        .lineLimit(3)
                    Spacer(minLength: 10)
                    StatusPill(status: draftStatus)
                }

                HStack(spacing: 8) {
                    DetailMiniPill(systemName: "folder.fill", text: task.module, tint: SeqraIOSPalette.accentBright)
                    DetailMiniPill(systemName: "person.fill", text: task.owner, tint: SeqraIOSPalette.green)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 20)
                .fill(SeqraIOSPalette.detailHeroBackground)
                .overlay(RoundedRectangle(cornerRadius: 20).fill(taskNoteBackgroundColor(task).opacity(0.24)))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(taskAccentColor(task).opacity(0.32), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.20), radius: 12, x: 0, y: 5)
        }
    }

    private var detailGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            DetailMetric(systemName: "calendar.badge.clock", label: "开始日期", value: shortDateFormatter.string(from: task.startDate), tint: SeqraIOSPalette.blue)
            DetailMetric(systemName: "calendar", label: "截止日期", value: shortDateFormatter.string(from: task.dueDate), tint: SeqraIOSPalette.orange)
            DetailMetric(systemName: "flag.fill", label: "优先级", value: task.priority.rawValue, tint: priorityColor(task.priority))
            DetailMetric(systemName: "clock.badge.checkmark", label: "进度", value: draftStatus.rawValue, tint: statusColor(draftStatus))
        }
    }

    private var noteBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("便签")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(SeqraIOSPalette.text)
                Spacer()
                Text("快速更新")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SeqraIOSPalette.secondaryText)
            }

            TextEditor(text: $draftNote)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(SeqraIOSPalette.text.opacity(0.88))
                .lineSpacing(3)
                .frame(minHeight: 112)
                .scrollContentBackground(.hidden)
                .padding(16)
                .background(SeqraIOSPalette.cardSurface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(SeqraIOSPalette.glassStroke, lineWidth: 1)
                )
        }
    }

    private var quickStatusBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("快速推进")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(SeqraIOSPalette.text)
                Spacer()
                Text("完整修改请点编辑")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SeqraIOSPalette.secondaryText)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(TaskStatus.allCases, id: \.self) { status in
                    Button {
                        SeqraHaptics.selection()
                        withAnimation(seqraQuickAnimation) {
                            draftStatus = status
                        }
                    } label: {
                        Label(status.rawValue, systemImage: status == draftStatus ? "checkmark.circle.fill" : "circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DetailActionButtonStyle(tint: statusColor(status), isFilled: status == draftStatus))
                }
            }
        }
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            Button {
                applyDraftChanges()
            } label: {
                Label(didApply ? "已应用" : "应用调整", systemImage: didApply ? "checkmark.circle" : "checkmark.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DetailActionButtonStyle(tint: SeqraIOSPalette.blue, isFilled: true, isPrimary: true))
            .disabled(!hasDraftChanges || didApply)

            Button {
                SeqraHaptics.light()
                onEdit()
            } label: {
                Label("编辑完整信息", systemImage: "square.and.pencil")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DetailActionButtonStyle(tint: SeqraIOSPalette.accentBright, isFilled: false))
        }
    }

    private func applyDraftChanges() {
        let cleanNote = draftNote.trimmingCharacters(in: .whitespacesAndNewlines)
        SeqraHaptics.success()
        withAnimation(seqraQuickAnimation) {
            didApply = true
        }
        onApply(draftStatus, cleanNote)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
            dismiss()
        }
    }
}

private struct DetailAppliedToast: View {
    var body: some View {
        Label("已应用调整", systemImage: "checkmark.circle.fill")
            .font(.caption.weight(.bold))
            .foregroundStyle(SeqraIOSPalette.green)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(SeqraIOSPalette.cardSurface, in: Capsule())
            .overlay(Capsule().stroke(SeqraIOSPalette.green.opacity(0.18), lineWidth: 1))
            .shadow(color: SeqraIOSPalette.green.opacity(0.14), radius: 8, x: 0, y: 4)
    }
}

private struct DetailMiniPill: View {
    let systemName: String
    let text: String
    let tint: Color

    var body: some View {
        Label(text, systemImage: systemName)
            .font(.caption.weight(.bold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(SeqraIOSPalette.accentSoft, in: Capsule())
            .overlay(Capsule().stroke(tint.opacity(0.16), lineWidth: 1))
    }
}

private struct DetailMetric: View {
    let systemName: String
    let label: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(tint)
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.secondaryText)
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.text)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(SeqraIOSPalette.cardSurface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(SeqraIOSPalette.glassStroke, lineWidth: 1)
        )
    }
}

private struct DetailActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    let tint: Color
    let isFilled: Bool
    var isPrimary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold))
            .foregroundStyle(foregroundColor)
            .padding(.vertical, 13)
            .background(Capsule().fill(backgroundStyle))
            .overlay(Capsule().stroke(strokeColor, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1) : 0.55)
            .animation(seqraQuickAnimation, value: configuration.isPressed)
    }

    private var foregroundColor: Color {
        guard isEnabled else { return SeqraIOSPalette.disabledText }
        return isFilled ? .white : tint
    }

    private var backgroundStyle: AnyShapeStyle {
        guard isEnabled else { return AnyShapeStyle(SeqraIOSPalette.disabledSurface) }
        if isPrimary {
            return AnyShapeStyle(SeqraIOSPalette.primaryButtonBackground)
        }
        if isFilled {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [tint.opacity(0.86), tint.opacity(0.70)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        }
        return AnyShapeStyle(SeqraIOSPalette.controlSurface)
    }

    private var strokeColor: Color {
        guard isEnabled else { return SeqraIOSPalette.disabledStroke }
        return isFilled ? tint.opacity(0.24) : SeqraIOSPalette.glassStroke
    }
}

private struct EditorTextFieldRow: View {
    let systemName: String
    let title: String
    @Binding var text: String
    let placeholder: String

    var body: some View {
        HStack(spacing: 12) {
            EditorRowIcon(systemName: systemName)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.secondaryText)
                .frame(width: 70, alignment: .leading)
            TextField(placeholder, text: $text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SeqraIOSPalette.text)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 4)
    }
}

private struct EditorOptionMenuRow: View {
    let systemName: String
    let title: String
    @Binding var selection: String
    let options: [String]

    var body: some View {
        HStack(spacing: 12) {
            EditorRowIcon(systemName: systemName)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.secondaryText)
            Spacer()
            CompactOptionPopover(
                options: options,
                onSelect: { option in
                        selection = option
                }
            ) {
                EditorValuePill(text: selection, systemName: "chevron.up.chevron.down")
            }
        }
        .padding(.vertical, 4)
    }
}

private struct EditorDateRow: View {
    let systemName: String
    let title: String
    @Binding var date: Date
    @State private var isPickingDate = false

    var body: some View {
        HStack(spacing: 12) {
            EditorRowIcon(systemName: systemName)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.secondaryText)
            Spacer()
            Button {
                isPickingDate = true
            } label: {
                EditorValuePill(text: editorDateFormatter.string(from: date))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .sheet(isPresented: $isPickingDate) {
            NavigationStack {
                DatePicker(title, selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                    .padding(20)
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { isPickingDate = false }
                        }
                    }
            }
            .presentationDetents([.medium])
        }
    }
}

private struct EditorValuePill: View {
    let text: String
    var systemName: String?

    var body: some View {
        HStack(spacing: 5) {
            Text(text)
                .lineLimit(1)
                .multilineTextAlignment(.center)
            if let systemName {
                Image(systemName: systemName)
                    .font(.system(size: 10, weight: .bold))
            }
        }
        .font(.subheadline.weight(.bold))
        .foregroundStyle(SeqraIOSPalette.text)
        .frame(minHeight: 34)
        .padding(.horizontal, 12)
        .background(SeqraIOSPalette.controlSurface, in: Capsule())
        .overlay(Capsule().stroke(SeqraIOSPalette.glassStroke, lineWidth: 1))
    }
}

private struct EditorChipGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.secondaryText)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], alignment: .leading, spacing: 8) {
                content()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct EditorColorGrid: View {
    let title: String
    let colors: [String]
    @Binding var selection: String

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.secondaryText)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                ForEach(colors, id: \.self) { color in
                    Button {
                        selection = color
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(taskAccentColor(color))
                                .frame(width: 7, height: 7)
                            Text(noteColorTitle(color))
                                .lineLimit(1)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(taskAccentColor(color))
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(taskNoteBackgroundColor(color), in: Capsule())
                        .overlay(
                            Capsule()
                                .stroke(selection == color ? taskAccentColor(color) : SeqraIOSPalette.stroke.opacity(0.46), lineWidth: selection == color ? 2 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct EditorChip: View {
    let title: String
    let isSelected: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(isSelected ? .white : tint)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(isSelected ? tint : tint.opacity(0.11), in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(isSelected ? tint.opacity(0.0) : tint.opacity(0.10), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct EditorRowIcon: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(SeqraIOSPalette.tertiaryText)
            .frame(width: 24, height: 24)
            .background(SeqraIOSPalette.controlSurface, in: Circle())
    }
}


private struct DeadlineHeader: View {
    let title: String
    let count: Int
    let tone: Color

    var body: some View {
        HStack {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(SeqraIOSPalette.text)
            Spacer()
            Text("\(count)")
                .font(.caption2.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.tertiaryText)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(SeqraIOSPalette.cardSurface, in: Capsule())
                .overlay(Capsule().stroke(SeqraIOSPalette.glassStroke, lineWidth: 1))
        }
        .padding(.horizontal, 4)
    }
}

private struct EmptyPanel: View {
    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(SeqraIOSPalette.secondaryText)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SeqraIOSPalette.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .flatGlassCard()
    }
}

private struct StatusPill: View {
    let status: TaskStatus
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(statusColor(status))
                .frame(width: 7, height: 7)
            Text(status.rawValue)
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(statusColor(status))
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(statusBackground, in: Capsule())
        .animation(seqraQuickAnimation, value: status)
    }

    private var statusBackground: Color {
        guard colorScheme == .dark else {
            return statusColor(status).opacity(0.11)
        }
        switch status {
        case .todo: return SeqraIOSPalette.todoBackground
        case .planning: return SeqraIOSPalette.accentSoft
        case .active: return SeqraIOSPalette.warningBackground
        case .done: return SeqraIOSPalette.connectedBackground
        }
    }
}

private struct ConnectionPill: View {
    let isPaired: Bool
    let isConnected: Bool

    private var statusText: String {
        if !isPaired { return "未连接" }
        return isConnected ? "已连接" : "离线"
    }
    private var statusColor: Color {
        if !isPaired { return SeqraIOSPalette.tertiaryText }
        return isConnected ? SeqraIOSPalette.green : SeqraIOSPalette.orange
    }
    private var statusBg: Color {
        if !isPaired { return SeqraIOSPalette.controlSurface }
        return isConnected ? SeqraIOSPalette.connectedBackground : SeqraIOSPalette.warningBackground
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: isConnected ? "wifi" : "wifi.exclamationmark")
            Text(statusText)
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(statusColor)
        .frame(minWidth: 72)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(statusBg, in: Capsule())
        .overlay(Capsule().stroke(statusColor.opacity(0.18), lineWidth: 1))
    }
}

// MARK: - Settings Pill Tap Environment

private struct SettingsSectionTitle: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colorScheme == .light ? SeqraIOSPalette.lightSettingsTitle : SeqraIOSPalette.tertiaryText)
            .textCase(nil)
            .padding(.top, 10)
            .padding(.bottom, 0)
    }
}

private struct SettingsSectionCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(cardStroke, lineWidth: 1)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(colorScheme == .light ? Color.white.opacity(0.85) : Color.clear, lineWidth: 0.7)
                        .blendMode(.screen)
                )
                .shadow(color: Color.black.opacity(colorScheme == .light ? 0.06 : 0.18), radius: colorScheme == .light ? 18 : 12, x: 0, y: colorScheme == .light ? 8 : 6)
        }
    }

    private var cardBackground: AnyShapeStyle {
        colorScheme == .light
            ? AnyShapeStyle(SeqraIOSPalette.lightSettingsSectionBackground)
            : AnyShapeStyle(SeqraIOSPalette.cardBackground)
    }

    private var cardStroke: Color {
        colorScheme == .light ? SeqraIOSPalette.lightSettingsSectionStroke : SeqraIOSPalette.glassStroke
    }
}

private struct SettingsSectionDivider: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(colorScheme == .light ? SeqraIOSPalette.lightSettingsDivider : SeqraIOSPalette.glassStroke)
            .frame(height: 1)
            .padding(.leading, 54)
    }
}

private struct SettingsActionRow: View {
    let systemName: String
    let title: String
    let subtitle: String
    let tint: Color
    let isLoading: Bool
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            SettingsIcon(systemName: systemName, tint: tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(SeqraIOSPalette.text)
                Text(subtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SeqraIOSPalette.tertiaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer()
            Button {
                guard !isLoading else { return }
                SeqraHaptics.light()
                action()
            } label: {
                if isLoading {
                    ProgressView()
                        .frame(width: 58, height: 34)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                } else {
                    Text(actionTitle)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isLoading ? SeqraIOSPalette.disabledText : actionForeground)
                        .frame(width: 58, height: 34)
                        .background(isLoading ? SeqraIOSPalette.disabledSurface : actionBackground, in: Capsule())
                        .overlay(Capsule().stroke(isLoading ? SeqraIOSPalette.disabledStroke : tint.opacity(0.18), lineWidth: 1))
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .buttonStyle(.plain)
            .disabled(isLoading)
            .opacity(isLoading ? 0.72 : 1)
            .animation(seqraQuickAnimation, value: isLoading)
        }
        .padding(.vertical, 12)
    }

    private var actionForeground: Color {
        switch systemName {
        case _ where systemName.contains("arrow.down"):
            return SeqraIOSPalette.pullText
        case _ where systemName.contains("arrow.up"):
            return SeqraIOSPalette.green
        case _ where systemName.contains("link"):
            return SeqraIOSPalette.purple
        default:
            return tint
        }
    }

    private var actionBackground: Color {
        switch systemName {
        case _ where systemName.contains("arrow.down"):
            return SeqraIOSPalette.pullBackground
        case _ where systemName.contains("arrow.up"):
            return SeqraIOSPalette.connectedBackground
        case _ where systemName.contains("link"):
            return SeqraIOSPalette.purpleBackground
        default:
            return tint.opacity(0.12)
        }
    }
}

private struct SettingsStaticRow: View {
    let systemName: String
    let title: String
    let detail: String
    let tint: Color

    var body: some View {
        HStack(spacing: 16) {
            SettingsIcon(systemName: systemName, tint: tint)
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(SeqraIOSPalette.text)
            Spacer()
            Text(detail)
                .font(.caption.weight(.medium))
                .foregroundStyle(SeqraIOSPalette.tertiaryText)
        }
        .padding(.vertical, 12)
    }
}

private struct SettingsNavigationRow: View {
    let systemName: String
    let title: String
    let detail: String
    let tint: Color
    var onPillTap: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 16) {
            SettingsIcon(systemName: systemName, tint: tint)
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(SeqraIOSPalette.text)
            Spacer()
            if !detail.isEmpty {
                if let onPillTap {
                    Button {
                        onPillTap()
                    } label: {
                        SettingsDetailPill(text: detail, tint: detailForeground, background: detailBackground)
                    }
                    .buttonStyle(.plain)
                } else {
                    SettingsDetailPill(text: detail, tint: detailForeground, background: detailBackground)
                }
            }
        }
        .padding(.vertical, 12)
    }

    private var detailForeground: Color {
        switch systemName {
        case _ where systemName.contains("exclamationmark"):
            return SeqraIOSPalette.orange
        case _ where systemName.contains("trash"):
            return SeqraIOSPalette.red
        default:
            return tint
        }
    }

    private var detailBackground: Color {
        switch systemName {
        case _ where systemName.contains("exclamationmark"):
            return SeqraIOSPalette.warningBackground
        case _ where systemName.contains("trash"):
            return SeqraIOSPalette.dangerBackground
        default:
            return SeqraIOSPalette.controlSurface
        }
    }
}

private struct SettingsPickerRow<Content: View>: View {
    let systemName: String
    let title: String
    let tint: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 16) {
            SettingsIcon(systemName: systemName, tint: tint)
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(SeqraIOSPalette.text)
            Spacer()
            content()
                .font(.caption.weight(.bold))
                .tint(SeqraIOSPalette.secondaryText)
                .frame(minWidth: 104, minHeight: 34)
                .background(SeqraIOSPalette.controlSurface, in: Capsule())
                .overlay(Capsule().stroke(SeqraIOSPalette.glassStroke, lineWidth: 1))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .padding(.vertical, 12)
    }
}

private struct SettingsDetailPill: View {
    let text: String
    var systemName: String?
    var tint: Color = SeqraIOSPalette.secondaryText
    var background: Color = SeqraIOSPalette.controlSurface

    var body: some View {
        HStack(spacing: 5) {
            Text(text)
                .lineLimit(1)
            if let systemName {
                Image(systemName: systemName)
                    .font(.system(size: 10, weight: .bold))
            }
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(tint)
        .frame(minWidth: 104, minHeight: 34)
        .background(background, in: Capsule())
        .overlay(Capsule().stroke(tint.opacity(0.16), lineWidth: 1))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

private struct SettingsIcon: View {
    let systemName: String
    let tint: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(iconBackground)
                .frame(width: 38, height: 38)
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(iconForeground)
        }
    }

    private var iconForeground: Color {
        systemName.contains("arrow.down") ? SeqraIOSPalette.pullText : (systemName.contains("desktop") ? SeqraIOSPalette.accentBright : tint)
    }

    private var iconBackground: Color {
        switch systemName {
        case _ where systemName.contains("arrow.down"):
            return SeqraIOSPalette.pullBackground
        case _ where systemName.contains("desktop"):
            return SeqraIOSPalette.accentSoft
        case _ where systemName.contains("arrow.up"):
            return SeqraIOSPalette.connectedBackground
        case _ where systemName.contains("link"):
            return SeqraIOSPalette.purpleBackground
        case _ where systemName.contains("trash"):
            return SeqraIOSPalette.dangerBackground
        case _ where systemName.contains("exclamationmark") || systemName.contains("bell") || systemName.contains("calendar"):
            return SeqraIOSPalette.warningBackground
        default:
            return tint.opacity(0.14)
        }
    }
}

private struct TaskEditorView: View {
    let task: TaskItem?
    let modelContext: ModelContext
    let onSaved: (TaskItem, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var module: String
    @State private var owner: String
    @State private var priority: TaskPriority
    @State private var status: TaskStatus
    @State private var noteColorRaw: String
    @State private var note: String
    @State private var startDate: Date
    @State private var dueDate: Date
    @State private var saveError: String?

    private let modules = ["内容生产", "客户交付", "效率工具", "运营管理", "个人事务"]
    private let noteColors = ["sage", "sky", "lavender", "wheat", "peach", "paper"]

    init(task: TaskItem?, modelContext: ModelContext, onSaved: @escaping (TaskItem, Bool) -> Void) {
        self.task = task
        self.modelContext = modelContext
        self.onSaved = onSaved
        _title = State(initialValue: task?.title ?? "")
        _module = State(initialValue: task?.module ?? "内容生产")
        _owner = State(initialValue: task?.owner ?? "我")
        _priority = State(initialValue: task?.priority ?? .medium)
        _status = State(initialValue: task?.status ?? .todo)
        _noteColorRaw = State(initialValue: task?.noteColorRaw ?? "paper")
        _note = State(initialValue: task?.note ?? "")
        _startDate = State(initialValue: task?.startDate ?? Date())
        _dueDate = State(initialValue: task?.dueDate ?? plannerCalendar.date(byAdding: .day, value: 1, to: Date())!)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    editorPanel("任务信息") {
                        EditorTextFieldRow(systemName: "text.cursor", title: "任务名称", text: $title, placeholder: "输入任务名称")
                        EditorOptionMenuRow(systemName: "folder.fill", title: "模块分类", selection: $module, options: modules)
                        EditorTextFieldRow(systemName: "person.fill", title: "负责人", text: $owner, placeholder: "我")
                        EditorDateRow(systemName: "calendar.badge.clock", title: "开始日期", date: $startDate)
                        EditorDateRow(systemName: "calendar", title: "截止日期", date: $dueDate)
                    }

                    editorPanel("状态") {
                        EditorChipGroup(title: "优先级") {
                            ForEach(TaskPriority.allCases, id: \.self) { option in
                                EditorChip(title: option.rawValue, isSelected: priority == option, tint: priorityColor(option)) {
                                    priority = option
                                }
                            }
                        }
                        EditorChipGroup(title: "进度") {
                            ForEach(TaskStatus.allCases, id: \.self) { option in
                                EditorChip(title: option.rawValue, isSelected: status == option, tint: statusColor(option)) {
                                    status = option
                                }
                            }
                        }
                        EditorColorGrid(title: "卡片颜色", colors: noteColors, selection: $noteColorRaw)
                    }

                    editorPanel("便签") {
                        TextEditor(text: $note)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(SeqraIOSPalette.text)
                            .frame(minHeight: 118)
                            .padding(10)
                            .scrollContentBackground(.hidden)
                            .background(SeqraIOSPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(SeqraIOSPalette.stroke.opacity(0.5), lineWidth: 1)
                            )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .background(appScreenBackground)
            .navigationTitle(task == nil ? "添加任务" : "编辑任务")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .tint(SeqraIOSPalette.text)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("保存失败", isPresented: Binding(
                get: { saveError != nil },
                set: { if !$0 { saveError = nil } }
            )) {
                Button("确定") { saveError = nil }
            } message: {
                Text(saveError ?? "")
            }
        }
    }

    private func editorPanel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(SeqraIOSPalette.text)
            VStack(spacing: 12) {
                content()
            }
            .padding(14)
            .background(SeqraIOSPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(SeqraIOSPalette.stroke.opacity(0.46), lineWidth: 1)
            )
        }
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanOwner = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let savedTask: TaskItem
        let isNewTask: Bool
        if let task {
            let target = persistentEditableTask(for: task)
            applyEditorValues(to: target, cleanTitle: cleanTitle, cleanOwner: cleanOwner, cleanNote: cleanNote)
            if target !== task {
                applyEditorValues(to: task, cleanTitle: cleanTitle, cleanOwner: cleanOwner, cleanNote: cleanNote)
            }
            savedTask = target
            isNewTask = false
        } else {
            let now = Date()
            let cleanStart = plannerCalendar.startOfDay(for: startDate)
            let cleanDue = max(plannerCalendar.startOfDay(for: dueDate), cleanStart)
            let newTask = TaskItem(
                title: cleanTitle,
                module: module,
                owner: cleanOwner.isEmpty ? "我" : cleanOwner,
                priority: priority,
                status: status,
                noteColorRaw: noteColorRaw,
                note: cleanNote,
                startDate: cleanStart,
                dueDate: cleanDue,
                createdAt: now,
                updatedAt: now,
                syncStatus: .pendingCreate,
                lastModifiedBy: "ios",
                lastSyncedAt: nil
            )
            modelContext.insert(newTask)
            savedTask = newTask
            isNewTask = true
        }
        do {
            try modelContext.save()
            onSaved(savedTask, isNewTask)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }

    private func persistentEditableTask(for task: TaskItem) -> TaskItem {
        let descriptor = FetchDescriptor<TaskItem>()
        if let localTask = ((try? modelContext.fetch(descriptor)) ?? []).first(where: { $0.id == task.id }) {
            return localTask
        }

        let copy = TaskItem(
            id: task.id,
            title: task.title,
            module: task.module,
            owner: task.owner,
            priority: task.priority,
            status: task.status,
            noteColorRaw: task.noteColorRaw,
            note: task.note,
            startDate: task.startDate,
            dueDate: task.dueDate,
            createdAt: task.createdAt,
            updatedAt: task.updatedAt,
            deletedAt: task.deletedAt,
            sortOrder: task.sortOrder,
            version: task.version,
            syncStatus: task.syncStatus,
            lastModifiedBy: task.lastModifiedBy,
            lastSyncedAt: task.lastSyncedAt,
            conflictRemoteSnapshotJSON: task.conflictRemoteSnapshotJSON
        )
        modelContext.insert(copy)
        return copy
    }

    private func applyEditorValues(to task: TaskItem, cleanTitle: String, cleanOwner: String, cleanNote: String) {
        task.title = cleanTitle
        task.module = module
        task.owner = cleanOwner.isEmpty ? "我" : cleanOwner
        task.priority = priority
        task.status = status
        task.noteColorRaw = noteColorRaw
        task.note = cleanNote
        task.startDate = plannerCalendar.startOfDay(for: startDate)
        task.dueDate = max(plannerCalendar.startOfDay(for: dueDate), plannerCalendar.startOfDay(for: startDate))
        task.updatedAt = Date()
        task.version += 1
        task.syncStatus = .pendingUpdate
        task.lastModifiedBy = "ios"
        task.lastSyncedAt = nil
        task.conflictRemoteSnapshotJSON = nil
    }
}

// MARK: - Models and Helpers

private enum AppTab: String, CaseIterable {
    case board
    case today
    case todo
    case settings

    var title: String {
        switch self {
        case .board: return "看板"
        case .today: return "今日"
        case .todo: return "待办"
        case .settings: return "设置"
        }
    }

    var systemImage: String {
        switch self {
        case .board: return "square.grid.2x2.fill"
        case .today: return "calendar"
        case .todo: return "checklist.checked"
        case .settings: return "gearshape.fill"
        }
    }
}

private enum BoardPeriod: String, CaseIterable {
    case week
    case month
    case quarter
    case all

    var title: String {
        switch self {
        case .week: return "本周工作"
        case .month: return "本月工作"
        case .quarter: return "本季度工作"
        case .all: return "全览"
        }
    }

    var shortTitle: String {
        switch self {
        case .week: return "周"
        case .month: return "月"
        case .quarter: return "季度"
        case .all: return "全览"
        }
    }

    func subtitle(relativeTo date: Date) -> String {
        switch self {
        case .week:
            return weekRangeFormatter(date)
        case .month:
            return monthFormatter.string(from: date)
        case .quarter:
            let month = Calendar.current.component(.month, from: date)
            return "\(Calendar.current.component(.year, from: date)) Q\(((month - 1) / 3) + 1)"
        case .all:
            return "全部未删除任务"
        }
    }

    func contains(_ task: TaskItem, relativeTo date: Date) -> Bool {
        let range = dateRange(relativeTo: date)
        let start = plannerCalendar.startOfDay(for: task.startDate)
        let end = plannerCalendar.startOfDay(for: max(task.dueDate, task.startDate))
        return start <= range.upperBound && end >= range.lowerBound
    }

    func dateRange(relativeTo date: Date) -> ClosedRange<Date> {
        let calendar = plannerCalendar
        let anchor = calendar.startOfDay(for: date)
        let start: Date
        let end: Date

        switch self {
        case .week:
            let weekday = calendar.component(.weekday, from: anchor)
            let delta = (weekday + 5) % 7
            start = calendar.date(byAdding: .day, value: -delta, to: anchor) ?? anchor
            end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        case .month:
            let components = calendar.dateComponents([.year, .month], from: anchor)
            start = calendar.date(from: components) ?? anchor
            end = calendar.date(byAdding: DateComponents(month: 1, day: -1), to: start) ?? start
        case .quarter:
            let year = calendar.component(.year, from: anchor)
            let month = calendar.component(.month, from: anchor)
            let quarterStartMonth = ((month - 1) / 3) * 3 + 1
            start = calendar.date(from: DateComponents(year: year, month: quarterStartMonth, day: 1)) ?? anchor
            end = calendar.date(byAdding: DateComponents(month: 3, day: -1), to: start) ?? start
        case .all:
            start = calendar.date(from: DateComponents(year: 1900, month: 1, day: 1)) ?? anchor
            end = calendar.date(from: DateComponents(year: 2100, month: 12, day: 31)) ?? anchor
        }

        return calendar.startOfDay(for: start)...calendar.startOfDay(for: end)
    }
}

private enum SortMode: String, CaseIterable {
    case deadline
    case priority
    case status

    var title: String {
        switch self {
        case .deadline: return "按截止日期"
        case .priority: return "按优先级"
        case .status: return "按进度"
        }
    }
}

private enum TodoFilter: String, CaseIterable {
    case all
    case planning
    case active

    var title: String {
        switch self {
        case .all: return "全部"
        case .planning: return "规划中"
        case .active: return "推进中"
        }
    }

    func includes(_ task: TaskItem) -> Bool {
        switch self {
        case .all: return true
        case .planning: return task.status == .todo || task.status == .planning
        case .active: return task.status == .active
        }
    }
}

private enum BoardCompletionFilter: String, CaseIterable {
    case unfinished
    case done

    var title: String {
        switch self {
        case .unfinished: return "未完成"
        case .done: return "已完成"
        }
    }

    func includes(_ task: TaskItem) -> Bool {
        switch self {
        case .unfinished: return task.status != .done
        case .done: return task.status == .done
        }
    }
}

enum TaskCardDensity {
    case board
    case todo
}

private struct ConflictPreflightReport {
    var conflicts = 0
    var snapshotsBackfilled = 0
}

private enum TaskEditorRoute: Identifiable {
    case new(UUID)
    case edit(TaskItem)

    var id: String {
        switch self {
        case .new(let id): return "new-\(id.uuidString)"
        case .edit(let task): return "edit-\(task.id.uuidString)"
        }
    }

    var task: TaskItem? {
        switch self {
        case .new: return nil
        case .edit(let task): return task
        }
    }
}

private enum ColorSchemeChoice: String, CaseIterable {
    case system
    case light
    case dark

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    static func load() -> ColorSchemeChoice {
        ColorSchemeChoice(rawValue: UserDefaults.standard.string(forKey: "seqra.ios.colorScheme") ?? "") ?? .system
    }

    func save() {
        UserDefaults.standard.set(rawValue, forKey: "seqra.ios.colorScheme")
    }
}

private struct DeadlineGroup: Identifiable {
    let id: String
    let title: String
    let tone: Color
    let tasks: [TaskItem]

    static func groups(for tasks: [TaskItem]) -> [DeadlineGroup] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let dayAfterTomorrow = calendar.date(byAdding: .day, value: 2, to: today)!
        let nextWeek = calendar.date(byAdding: .day, value: 7, to: today)!

        let overdue = tasks.filter { $0.dueDate < today }
        let todayTasks = tasks.filter { calendar.isDate($0.dueDate, inSameDayAs: today) }
        let tomorrowTasks = tasks.filter { calendar.isDate($0.dueDate, inSameDayAs: tomorrow) }
        let laterThisWeek = tasks.filter { $0.dueDate >= dayAfterTomorrow && $0.dueDate < nextWeek }
        let future = tasks.filter { $0.dueDate >= nextWeek }

        return [
            DeadlineGroup(id: "overdue", title: "已逾期", tone: SeqraIOSPalette.red, tasks: overdue),
            DeadlineGroup(id: "today", title: "今天截止", tone: SeqraIOSPalette.orange, tasks: todayTasks),
            DeadlineGroup(id: "tomorrow", title: "明天截止", tone: SeqraIOSPalette.blue, tasks: tomorrowTasks),
            DeadlineGroup(id: "week", title: "本周稍后", tone: SeqraIOSPalette.green, tasks: laterThisWeek),
            DeadlineGroup(id: "future", title: "以后", tone: SeqraIOSPalette.secondaryText, tasks: future)
        ]
        .filter { !$0.tasks.isEmpty }
    }
}

private extension View {
    func flatGlassCard() -> some View {
        background(
            RoundedRectangle(cornerRadius: 18)
                .fill(SeqraIOSPalette.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(SeqraIOSPalette.glassStroke, lineWidth: 1)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(SeqraIOSPalette.highlightStroke, lineWidth: 0.7)
                )
                .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)
        )
    }

    func settingsDeviceCard() -> some View {
        modifier(SettingsDeviceCardModifier())
    }
}

private struct SettingsDeviceCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(cardBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(cardStroke, lineWidth: 1)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(colorScheme == .light ? Color.white.opacity(0.85) : SeqraIOSPalette.highlightStroke, lineWidth: 0.7)
                            .blendMode(.screen)
                    )
                    .shadow(color: Color.black.opacity(colorScheme == .light ? 0.05 : 0.18), radius: colorScheme == .light ? 16 : 12, x: 0, y: colorScheme == .light ? 7 : 6)
            )
    }

    private var cardBackground: AnyShapeStyle {
        colorScheme == .light
            ? AnyShapeStyle(SeqraIOSPalette.lightSettingsDeviceBackground)
            : AnyShapeStyle(SeqraIOSPalette.cardBackground)
    }

    private var cardStroke: Color {
        colorScheme == .light ? SeqraIOSPalette.lightSettingsDeviceStroke : SeqraIOSPalette.glassStroke
    }
}

private extension TaskPriority {
    var rank: Int {
        switch self {
        case .high: return 3
        case .medium: return 2
        case .low: return 1
        }
    }
}

private extension TaskStatus {
    var rank: Int {
        switch self {
        case .todo: return 0
        case .planning: return 1
        case .active: return 2
        case .done: return 3
        }
    }
}

private func taskAccentColor(_ task: TaskItem) -> Color {
    switch task.noteColorRaw {
    case "paper": return SeqraIOSPalette.adaptiveSurface(light: (0.56, 0.63, 0.71), dark: (0.56, 0.62, 0.64))
    case "sky", "blue", "mistBlue": return SeqraIOSPalette.adaptiveSurface(light: (0.44, 0.72, 0.87), dark: (0.31, 0.62, 0.90))
    case "sage", "green", "mint": return SeqraIOSPalette.adaptiveSurface(light: (0.47, 0.78, 0.63), dark: (0.36, 0.83, 0.64))
    case "wheat", "orange", "amber": return SeqraIOSPalette.adaptiveSurface(light: (0.88, 0.68, 0.44), dark: (0.91, 0.65, 0.29))
    case "peach", "red", "rose": return SeqraIOSPalette.adaptiveSurface(light: (0.87, 0.56, 0.64), dark: (0.83, 0.54, 0.66))
    case "purple", "lavender": return SeqraIOSPalette.adaptiveSurface(light: (0.66, 0.60, 0.91), dark: (0.65, 0.55, 0.91))
    default:
        switch task.priority {
        case .high: return SeqraIOSPalette.red
        case .medium: return SeqraIOSPalette.orange
        case .low: return SeqraIOSPalette.green
        }
    }
}

private func taskAccentColor(_ rawValue: String) -> Color {
    switch rawValue {
    case "paper": return SeqraIOSPalette.adaptiveSurface(light: (0.56, 0.63, 0.71), dark: (0.56, 0.62, 0.64))
    case "sky", "blue", "mistBlue": return SeqraIOSPalette.adaptiveSurface(light: (0.44, 0.72, 0.87), dark: (0.31, 0.62, 0.90))
    case "sage", "green", "mint": return SeqraIOSPalette.adaptiveSurface(light: (0.47, 0.78, 0.63), dark: (0.36, 0.83, 0.64))
    case "wheat", "orange", "amber": return SeqraIOSPalette.adaptiveSurface(light: (0.88, 0.68, 0.44), dark: (0.91, 0.65, 0.29))
    case "peach", "red", "rose": return SeqraIOSPalette.adaptiveSurface(light: (0.87, 0.56, 0.64), dark: (0.83, 0.54, 0.66))
    case "purple", "lavender": return SeqraIOSPalette.adaptiveSurface(light: (0.66, 0.60, 0.91), dark: (0.65, 0.55, 0.91))
    default: return SeqraIOSPalette.secondaryText
    }
}

private func taskNoteBackgroundColor(_ task: TaskItem) -> Color {
    taskNoteBackgroundColor(task.noteColorRaw)
}

private func taskNoteBackgroundColor(_ rawValue: String) -> Color {
    switch rawValue {
    case "paper": return SeqraIOSPalette.adaptiveSurface(light: (0.93, 0.96, 0.98), dark: (0.08, 0.11, 0.13))
    case "sky", "blue", "mistBlue": return SeqraIOSPalette.adaptiveSurface(light: (0.90, 0.97, 1.00), dark: (0.07, 0.13, 0.17))
    case "sage", "green", "mint": return SeqraIOSPalette.adaptiveSurface(light: (0.91, 0.98, 0.95), dark: (0.07, 0.14, 0.12))
    case "wheat", "orange", "amber": return SeqraIOSPalette.adaptiveSurface(light: (1.00, 0.96, 0.88), dark: (0.15, 0.12, 0.08))
    case "peach", "red", "rose": return SeqraIOSPalette.adaptiveSurface(light: (1.00, 0.92, 0.95), dark: (0.14, 0.09, 0.13))
    case "purple", "lavender": return SeqraIOSPalette.adaptiveSurface(light: (0.95, 0.93, 1.00), dark: (0.12, 0.10, 0.17))
    default: return SeqraIOSPalette.cardSurface
    }
}

private func noteColorTitle(_ rawValue: String) -> String {
    switch rawValue {
    case "sage", "green", "mint": return "月雾青"
    case "sky", "blue", "mistBlue": return "冷湖蓝"
    case "purple", "lavender": return "薄藤紫"
    case "wheat", "orange", "amber": return "烛金琥珀"
    case "peach", "red", "rose": return "樱雾粉"
    case "paper": return "雾钢蓝"
    default: return "默认"
    }
}

private func compactOptionMenuWidth(for options: [String]) -> CGFloat {
    let maxCount = options.map(\.count).max() ?? 2
    return min(max(CGFloat(maxCount) * 24 + 44, 92), 172)
}

private func sortTasks(_ source: [TaskItem], by sortMode: SortMode) -> [TaskItem] {
    source.sorted { lhs, rhs in
        compareTasks(lhs, rhs, by: sortMode)
    }
}

private func compareTasks(_ lhs: TaskItem, _ rhs: TaskItem, by sortMode: SortMode) -> Bool {
    switch sortMode {
    case .deadline:
        return compareStableTaskFallback(lhs, rhs)
    case .priority:
        if lhs.priority.rank != rhs.priority.rank {
            return lhs.priority.rank > rhs.priority.rank
        }
        return compareStableTaskFallback(lhs, rhs)
    case .status:
        if lhs.status.rank != rhs.status.rank {
            return lhs.status.rank < rhs.status.rank
        }
        return compareStableTaskFallback(lhs, rhs)
    }
}

private func compareStableTaskFallback(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool {
    let calendar = plannerCalendar
    let lhsDueDay = calendar.startOfDay(for: lhs.dueDate)
    let rhsDueDay = calendar.startOfDay(for: rhs.dueDate)

    if lhsDueDay != rhsDueDay {
        return lhsDueDay < rhsDueDay
    }
    if lhs.sortOrder != rhs.sortOrder {
        return lhs.sortOrder < rhs.sortOrder
    }

    let titleCompare = lhs.title.localizedStandardCompare(rhs.title)
    if titleCompare != .orderedSame {
        return titleCompare == .orderedAscending
    }

    return lhs.id.uuidString < rhs.id.uuidString
}

private func taskListAnimationTokens(_ tasks: [TaskItem]) -> [String] {
    tasks.map { task in
        "\(task.id.uuidString)-\(task.statusRaw)-\(task.version)-\(task.deletedAt?.timeIntervalSince1970 ?? 0)"
    }
}

private func conflictDiffRows(for task: TaskItem) -> [ConflictDiffRow] {
    guard let remote = task.conflictRemoteSnapshot else { return [] }

    let candidates: [(id: String, label: String, local: String, remote: String)] = [
        ("title", "标题", task.title, remote.title),
        ("module", "模块", task.module, remote.module),
        ("owner", "负责人", task.owner, remote.owner),
        ("status", "状态", task.statusRaw, remote.statusRaw),
        ("priority", "优先级", task.priorityRaw, remote.priorityRaw),
        ("startDate", "开始日期", shortDateFormatter.string(from: task.startDate), shortDateFormatter.string(from: remote.startDate)),
        ("dueDate", "截止日期", shortDateFormatter.string(from: task.dueDate), shortDateFormatter.string(from: remote.dueDate)),
        ("noteColor", "卡片颜色", noteColorTitle(task.noteColorRaw), noteColorTitle(remote.noteColorRaw)),
        ("note", "备注", task.note, remote.note),
        ("deletedAt", "删除状态", task.deletedAt == nil ? "未删除" : "已删除", remote.deletedAt == nil ? "未删除" : "已删除"),
        ("version", "版本", "\(task.version)", "\(remote.version)")
    ]

    return candidates.compactMap { candidate in
        let localValue = candidate.local.trimmingCharacters(in: .whitespacesAndNewlines)
        let remoteValue = candidate.remote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard localValue != remoteValue else { return nil }
        return ConflictDiffRow(id: candidate.id, label: candidate.label, localValue: candidate.local, remoteValue: candidate.remote)
    }
}

private func priorityColor(_ priority: TaskPriority) -> Color {
    switch priority {
    case .high: return SeqraIOSPalette.red
    case .medium: return SeqraIOSPalette.orange
    case .low: return SeqraIOSPalette.green
    }
}

private func statusColor(_ status: TaskStatus) -> Color {
    switch status {
    case .todo: return SeqraIOSPalette.todo
    case .planning: return SeqraIOSPalette.blue
    case .active: return SeqraIOSPalette.orange
    case .done: return SeqraIOSPalette.green
    }
}

private let weekdayFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.calendar = plannerCalendar
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "E"
    return formatter
}()

private let dayFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.calendar = plannerCalendar
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "M/d"
    return formatter
}()

private let shortDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.calendar = plannerCalendar
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter
}()

private let compactTaskCardDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.calendar = plannerCalendar
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "yy-M-d"
    return formatter
}()

private let editorDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.calendar = plannerCalendar
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter
}()

private let monthFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.calendar = plannerCalendar
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "yyyy 年 M 月"
    return formatter
}()

private func weekRangeFormatter(_ date: Date) -> String {
    let range = BoardPeriod.week.dateRange(relativeTo: date)
    return "\(dayFormatter.string(from: range.lowerBound)) - \(dayFormatter.string(from: range.upperBound))"
}

private var appScreenBackground: LinearGradient {
    SeqraIOSPalette.appBackground
}

private let plannerCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.firstWeekday = 2
    calendar.locale = Locale(identifier: "zh_CN")
    calendar.timeZone = .current
    return calendar
}()

private struct PendingUpdateSnapshot: Codable {
    var id: String
    var title: String
    var module: String
    var owner: String
    var priorityRaw: String
    var statusRaw: String
    var noteColorRaw: String
    var note: String
    var startDate: Date
    var dueDate: Date
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    var sortOrder: Double
    var version: Int
    var syncStatusRaw: String
    var lastModifiedBy: String
    var lastSyncedAt: Date?
    var conflictRemoteSnapshotJSON: String?

    init(task: TaskItem) {
        id = task.id.uuidString
        title = task.title
        module = task.module
        owner = task.owner
        priorityRaw = task.priorityRaw
        statusRaw = task.statusRaw
        noteColorRaw = task.noteColorRaw
        note = task.note
        startDate = task.startDate
        dueDate = task.dueDate
        createdAt = task.createdAt
        updatedAt = task.updatedAt
        deletedAt = task.deletedAt
        sortOrder = task.sortOrder
        version = task.version
        syncStatusRaw = task.syncStatusRaw
        lastModifiedBy = task.lastModifiedBy
        lastSyncedAt = task.lastSyncedAt
        conflictRemoteSnapshotJSON = task.conflictRemoteSnapshotJSON
    }

    func toTaskItem() -> TaskItem {
        TaskItem(
            id: UUID(uuidString: id) ?? UUID(),
            title: title,
            module: module,
            owner: owner,
            priority: TaskPriority(rawValue: priorityRaw) ?? .medium,
            status: TaskStatus(rawValue: statusRaw) ?? .todo,
            noteColorRaw: noteColorRaw,
            note: note,
            startDate: startDate,
            dueDate: dueDate,
            createdAt: createdAt,
            updatedAt: updatedAt,
            deletedAt: deletedAt,
            sortOrder: sortOrder,
            version: version,
            syncStatus: TaskSyncStatus(rawValue: syncStatusRaw) ?? .pendingUpdate,
            lastModifiedBy: lastModifiedBy,
            lastSyncedAt: lastSyncedAt,
            conflictRemoteSnapshotJSON: conflictRemoteSnapshotJSON
        )
    }
}

private enum PendingUpdateQueue {
    private static let key = "seqra.pendingUpdateSnapshots"

    static func load() -> [PendingUpdateSnapshot] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let snapshots = try? JSONDecoder().decode([PendingUpdateSnapshot].self, from: data) else {
            return []
        }
        return snapshots
    }

    static func upsert(_ snapshot: PendingUpdateSnapshot) {
        var snapshots = load().filter { $0.id != snapshot.id }
        snapshots.append(snapshot)
        save(snapshots)
    }

    static func remove(ids: [String]) {
        let acceptedIDs = Set(ids)
        save(load().filter { !acceptedIDs.contains($0.id) })
    }

    private static func save(_ snapshots: [PendingUpdateSnapshot]) {
        guard let data = try? JSONEncoder().encode(snapshots) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

private enum PendingConflictQueue {
    private static let key = "seqra.pendingConflictSnapshots"

    static func load() -> [PendingUpdateSnapshot] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let snapshots = try? JSONDecoder().decode([PendingUpdateSnapshot].self, from: data) else {
            return []
        }
        return snapshots
    }

    static func upsert(_ snapshot: PendingUpdateSnapshot) {
        var snapshots = load().filter { $0.id != snapshot.id }
        snapshots.append(snapshot)
        save(snapshots)
    }

    static func remove(ids: [String]) {
        let removedIDs = Set(ids)
        save(load().filter { !removedIDs.contains($0.id) })
    }

    private static func save(_ snapshots: [PendingUpdateSnapshot]) {
        guard let data = try? JSONEncoder().encode(snapshots) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

private enum PulledTaskCache {
    private static let visibleKey = "seqra.pulledVisibleTaskSnapshots"
    private static let deletedKey = "seqra.pulledDeletedTaskSnapshots"

    static func load(serverURL: String? = UserDefaults.standard.string(forKey: "seqra.serverURL")) -> (visible: [PendingUpdateSnapshot], deleted: [PendingUpdateSnapshot]) {
        (loadSnapshots(forKey: key(visibleKey, serverURL: serverURL)), loadSnapshots(forKey: key(deletedKey, serverURL: serverURL)))
    }

    static func save(
        visible: [TaskItem],
        deleted: [TaskItem],
        serverURL: String? = UserDefaults.standard.string(forKey: "seqra.serverURL")
    ) {
        saveSnapshots(visible.map(PendingUpdateSnapshot.init(task:)), forKey: key(visibleKey, serverURL: serverURL))
        saveSnapshots(deleted.map(PendingUpdateSnapshot.init(task:)), forKey: key(deletedKey, serverURL: serverURL))
        UserDefaults.standard.removeObject(forKey: visibleKey)
        UserDefaults.standard.removeObject(forKey: deletedKey)
    }

    private static func loadSnapshots(forKey key: String) -> [PendingUpdateSnapshot] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let snapshots = try? JSONDecoder().decode([PendingUpdateSnapshot].self, from: data) else {
            return []
        }
        return snapshots
    }

    private static func saveSnapshots(_ snapshots: [PendingUpdateSnapshot], forKey key: String) {
        guard let data = try? JSONEncoder().encode(snapshots) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private static func key(_ base: String, serverURL: String?) -> String {
        let raw = serverURL?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !raw.isEmpty else {
            return "\(base).unpaired"
        }
        let namespace = Data(raw.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return "\(base).\(namespace)"
    }
}

/// Safely build a dictionary from tasks, handling duplicate IDs without crashing.
/// When duplicates exist, prefers higher version → newer updatedAt → incoming.
private func taskDictionary<Key: Hashable>(from tasks: [TaskItem], key: (TaskItem) -> Key) -> [Key: TaskItem] {
    Dictionary(tasks.map { (key($0), $0) }, uniquingKeysWith: { existing, incoming in
        if existing.version != incoming.version {
            return existing.version > incoming.version ? existing : incoming
        }
        if existing.updatedAt != incoming.updatedAt {
            return existing.updatedAt > incoming.updatedAt ? existing : incoming
        }
        return incoming
    })
}

private func isRejectedConflict(_ item: SyncPushItemDTO) -> Bool {
    let reason = item.reason?.lowercased()
    let status = item.status?.lowercased()
    return reason == "version_conflict"
        || reason == "conflict"
        || status == "version_conflict"
        || status == "conflict"
        || (item.clientVersion != nil && item.serverVersion != nil)
}

@discardableResult
private func markTaskDeletedForPush(_ task: TaskItem, in context: ModelContext) -> TaskItem {
    let descriptor = FetchDescriptor<TaskItem>()
    let localTask = ((try? context.fetch(descriptor)) ?? []).first { $0.id == task.id }

    let target: TaskItem
    if let localTask {
        target = localTask
    } else {
        let copy = TaskItem(
            id: task.id,
            title: task.title,
            module: task.module,
            owner: task.owner,
            priority: task.priority,
            status: task.status,
            noteColorRaw: task.noteColorRaw,
            note: task.note,
            startDate: task.startDate,
            dueDate: task.dueDate,
            createdAt: task.createdAt,
            updatedAt: task.updatedAt,
            deletedAt: task.deletedAt,
            sortOrder: task.sortOrder,
            version: task.version,
            syncStatus: task.syncStatus,
            lastModifiedBy: task.lastModifiedBy,
            lastSyncedAt: task.lastSyncedAt
        )
        context.insert(copy)
        target = copy
    }

    target.markDeleted()
    if target !== task {
        task.markDeleted()
    }
    try? context.save()
    return target
}

private func restoreTaskForPush(_ task: TaskItem, in context: ModelContext) -> TaskItem {
    let descriptor = FetchDescriptor<TaskItem>()
    let localTask = ((try? context.fetch(descriptor)) ?? []).first { $0.id == task.id }

    let target: TaskItem
    if let localTask {
        target = localTask
    } else {
        let copy = TaskItem(
            id: task.id,
            title: task.title,
            module: task.module,
            owner: task.owner,
            priority: task.priority,
            status: task.status,
            noteColorRaw: task.noteColorRaw,
            note: task.note,
            startDate: task.startDate,
            dueDate: task.dueDate,
            createdAt: task.createdAt,
            updatedAt: task.updatedAt,
            deletedAt: task.deletedAt,
            sortOrder: task.sortOrder,
            version: task.version,
            syncStatus: task.syncStatus,
            lastModifiedBy: task.lastModifiedBy,
            lastSyncedAt: task.lastSyncedAt
        )
        context.insert(copy)
        target = copy
    }

    target.deletedAt = nil
    target.updatedAt = Date()
    target.version += 1
    target.syncStatus = .pendingUpdate
    target.lastModifiedBy = "ios"
    target.lastSyncedAt = nil
    target.conflictRemoteSnapshotJSON = nil
    if target !== task {
        task.deletedAt = nil
        task.updatedAt = target.updatedAt
        task.version = target.version
        task.syncStatus = .pendingUpdate
        task.lastModifiedBy = "ios"
        task.lastSyncedAt = nil
        task.conflictRemoteSnapshotJSON = nil
    }
    try? context.save()
    return target
}

private func markTaskQuickEditForPush(_ task: TaskItem, status: TaskStatus, note: String, in context: ModelContext) -> TaskItem {
    let descriptor = FetchDescriptor<TaskItem>()
    let localTask = ((try? context.fetch(descriptor)) ?? []).first { $0.id == task.id }

    let target: TaskItem
    if let localTask {
        target = localTask
    } else {
        let copy = TaskItem(
            id: task.id,
            title: task.title,
            module: task.module,
            owner: task.owner,
            priority: task.priority,
            status: task.status,
            noteColorRaw: task.noteColorRaw,
            note: task.note,
            startDate: task.startDate,
            dueDate: task.dueDate,
            createdAt: task.createdAt,
            updatedAt: task.updatedAt,
            deletedAt: task.deletedAt,
            sortOrder: task.sortOrder,
            version: task.version,
            syncStatus: task.syncStatus,
            lastModifiedBy: task.lastModifiedBy,
            lastSyncedAt: task.lastSyncedAt,
            conflictRemoteSnapshotJSON: task.conflictRemoteSnapshotJSON
        )
        context.insert(copy)
        target = copy
    }

    target.status = status
    target.note = note
    target.updatedAt = Date()
    target.version += 1
    target.syncStatus = .pendingUpdate
    target.lastModifiedBy = "ios"
    target.lastSyncedAt = nil
    target.conflictRemoteSnapshotJSON = nil
    if target !== task {
        task.status = status
        task.note = note
        task.updatedAt = target.updatedAt
        task.version = target.version
        task.syncStatus = .pendingUpdate
        task.lastModifiedBy = "ios"
        task.lastSyncedAt = nil
        task.conflictRemoteSnapshotJSON = nil
    }
    try? context.save()
    return target
}

private func pendingPushCount(in context: ModelContext) -> Int {
    let descriptor = FetchDescriptor<TaskItem>()
    let localTasks = (try? context.fetch(descriptor)) ?? []
    let queuedDeletes = PendingDeleteQueue.load().map { $0.toTaskItem() }
    let queuedUpdates = PendingUpdateQueue.load().map { $0.toTaskItem() }
    return SyncService.pendingTasks(from: mergeTasksForPush(localTasks, queuedDeletes, queuedUpdates)).count
}

private func mergeTasksForPush(_ localTasks: [TaskItem], _ queuedDeletes: [TaskItem], _ queuedUpdates: [TaskItem]) -> [TaskItem] {
    var merged = taskDictionary(from: localTasks, key: { $0.id })
    for update in queuedUpdates {
        merged[update.id] = update
    }
    for tombstone in queuedDeletes {
        if let local = merged[tombstone.id], local.deletedAt != nil {
            continue
        }
        merged[tombstone.id] = tombstone
    }
    return Array(merged.values)
}

private func mergeTasksForDisplay(_ tasks: [TaskItem], _ additionalTasks: [TaskItem]) -> [TaskItem] {
    var merged = taskDictionary(from: tasks, key: { $0.id })
    for task in additionalTasks {
        merged[task.id] = task
    }
    return Array(merged.values)
}
