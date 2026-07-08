import Foundation
import SwiftData
import UIKit

// MARK: - Server DTO

struct ServerTaskDTO: Codable {
    var id: String
    var title: String
    var description: String?
    var module: String
    var status: String
    var priority: String
    var note_color: String?
    var owner_name: String
    var start_date: String
    var due_date: String
    var created_at: String?
    var updated_at: String?
    var sort_order: Double?
    var deleted_at: String?
    var version: Int?
    var last_modified_by: String?
    var sync_status: String?
}

struct SyncPushResponseDTO: Codable {
    var accepted: [SyncPushItemDTO]
    var rejected: [SyncPushItemDTO]
}

struct SyncPushItemDTO: Codable {
    var id: String
    var status: String?
    var version: Int?
    var task: ServerTaskDTO?
    var reason: String?
    var clientVersion: Int?
    var serverVersion: Int?
}

struct SyncMergeReport {
    var inserted = 0
    var updated = 0
    var preservedLocal = 0
    var visibleLocal = 0
}

struct ServerModuleDTO: Codable {
    var id: String
    var name: String
    var sort_order: Double?
    var deleted_at: String?
}

// MARK: - Sync Service

final class SyncService {
    private let urlSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    private var serverURL: String? {
        UserDefaults.standard.string(forKey: "seqra.serverURL")
    }

    /// Pull all non-deleted tasks from the desktop server.
    func fetchTasks() async throws -> [TaskItem] {
        guard let base = serverURL else {
            throw SyncError.notConfigured
        }

        let url = URL(string: base + "/api/v1/tasks?includeDeleted=1")!
        var request = URLRequest(url: url)
        request.httpMethod = "GET"

        let (data, response) = try await urlSession.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw SyncError.unreachable
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw SyncError.serverError(httpResponse.statusCode)
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ok = json["ok"] as? Bool, ok == true,
              let taskList = json["data"] as? [[String: Any]] else {
            throw SyncError.invalidResponse
        }

        let decoder = JSONDecoder()
        let dtoData = try JSONSerialization.data(withJSONObject: taskList)
        let dtos = try decoder.decode([ServerTaskDTO].self, from: dtoData)
        let tasks = dtos.map { $0.toTaskItem() }

        // Parse daily_task_placements — only update cache on successful parse.
        // Missing key or parse failure preserves existing cache.
        if let placementList = json["daily_task_placements"] as? [[String: Any]] {
            let placementDTOData = try? JSONSerialization.data(withJSONObject: placementList)
            if let placementDTOData,
               let placementDTOs = try? decoder.decode([ServerDailyPlacementDTO].self, from: placementDTOData) {
                let placements = placementDTOs.compactMap { dto -> DailyTaskPlacement? in
                    guard !dto.id.isEmpty, !dto.task_id.isEmpty else { return nil }
                    return dto.toPlacement()
                }
                DailyPlacementStore.shared.replaceAll(placements)
            } else {
                print("⚠️ [FetchTasks] failed to decode daily_task_placements, cache unchanged")
            }
        }

        // Parse modules if present
        if let moduleList = json["modules"] as? [[String: Any]] {
            let moduleDTOData = try? JSONSerialization.data(withJSONObject: moduleList)
            if let moduleDTOData,
               let moduleDTOs = try? decoder.decode([ServerModuleDTO].self, from: moduleDTOData) {
                SharedModuleStore.shared.replaceAll(moduleDTOs)
            }
        }

        let remoteDupLog = Dictionary(grouping: tasks, by: { $0.id }).filter { $0.value.count > 1 }
        if !remoteDupLog.isEmpty {
            print("⚠️ [FetchTasks] duplicate remote task ids from server:", remoteDupLog.mapValues { $0.count })
        }

        return tasks
    }

    /// POST a new daily task placement to the server.
    func addDailyTaskPlacement(date: String, taskId: String) async throws {
        guard let base = serverURL else {
            throw SyncError.notConfigured
        }
        let url = URL(string: base + "/api/v1/daily-task-placements")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: String] = ["date": date, "task_id": taskId]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (_, response) = try await urlSession.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw SyncError.serverError((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }

    /// DELETE a daily task placement from the server.
    func deleteDailyTaskPlacement(id: String) async throws {
        guard let base = serverURL else {
            throw SyncError.notConfigured
        }
        let url = URL(string: base + "/api/v1/daily-task-placements/" + id)!
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"

        let (_, response) = try await urlSession.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw SyncError.serverError((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }

    /// Flush all pending daily placement mutations to the server.
    /// Each mutation is attempted in FIFO order; failures stop the batch.
    /// Returns number of mutations that were successfully flushed.
    @discardableResult
    func flushPendingDailyMutations() async throws -> Int {
        let pending = DailyPlacementMutationStore.shared.loadAll()
        guard !pending.isEmpty else { return 0 }

        var succeeded: Set<String> = []
        var flushError: Error?

        for m in pending {
            do {
                switch m.type {
                case .add:
                    guard let taskId = m.taskId else { continue }
                    try await addDailyTaskPlacement(date: m.date, taskId: taskId)
                case .remove:
                    if let pid = m.placementId, !pid.hasPrefix("local-") {
                        try await deleteDailyTaskPlacement(id: pid)
                    }
                case .reorder:
                    guard let items = m.items else { continue }
                    var mapped = mapDailyReorderItems(items, date: m.date)
                    if mapped.count != items.count {
                        _ = try await fetchTasks()
                        mapped = mapDailyReorderItems(items, date: m.date)
                    }
                    guard mapped.count == items.count else {
                        throw SyncError.dailyPlacementMappingPending
                    }
                    try await patchDailyPlacementReorder(date: m.date, items: mapped)
                }
                succeeded.insert(m.id)
            } catch {
                flushError = error
                break
            }
        }

        if !succeeded.isEmpty {
            DailyPlacementMutationStore.shared.removeAll(ids: succeeded)
            // Refresh server placements
            let _ = try? await fetchTasks()
            // Clean up mutations already reflected on server
            cleanupStaleMutations()
        }
        if let flushError {
            throw flushError
        }
        return succeeded.count
    }

    private func mapDailyReorderItems(
        _ items: [PendingDailyPlacementMutation.ReorderItem],
        date: String
    ) -> [PendingDailyPlacementMutation.ReorderItem] {
        let serverPlacements = DailyPlacementStore.shared.loadAll()
        return items.compactMap { item in
            guard let placement = serverPlacements.first(where: {
                $0.taskId == item.id && $0.date == date && $0.deletedAt == nil
            }) else {
                return nil
            }
            return .init(id: placement.id, sortOrder: item.sortOrder)
        }
    }

    /// After a successful fetch, clear pending mutations that the server
    /// has already processed (e.g. add that now exists, remove that is gone).
    private func cleanupStaleMutations() {
        let serverPlacements = DailyPlacementStore.shared.loadAll()
        let pending = DailyPlacementMutationStore.shared.loadAll()
        var toRemove: Set<String> = []

        for m in pending {
            switch m.type {
            case .add:
                if let taskId = m.taskId,
                   serverPlacements.contains(where: { $0.taskId == taskId && $0.date == m.date && $0.deletedAt == nil }) {
                    toRemove.insert(m.id)
                }
            case .remove:
                if let pid = m.placementId,
                   !serverPlacements.contains(where: { $0.id == pid && $0.deletedAt == nil }) {
                    toRemove.insert(m.id)
                }
            case .reorder:
                break
            }
        }

        if !toRemove.isEmpty {
            DailyPlacementMutationStore.shared.removeAll(ids: toRemove)
        }
    }

    /// PATCH reorder for a date.
    private func patchDailyPlacementReorder(date: String, items: [PendingDailyPlacementMutation.ReorderItem]) async throws {
        guard let base = serverURL else { throw SyncError.notConfigured }
        let url = URL(string: base + "/api/v1/daily-task-placements/reorder")!
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "date": date,
            "items": items.map { ["id": $0.id, "sort_order": $0.sortOrder] }
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (_, response) = try await urlSession.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw SyncError.serverError((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
    }

    /// Lightweight health check — returns true if the server is reachable.
    func checkDesktopHealth() async -> Bool {
        guard let base = serverURL else { return false }
        guard let url = URL(string: base + "/health") else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 2
        do {
            let (data, response) = try await urlSession.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  json["ok"] as? Bool == true else { return false }
            return true
        } catch {
            return false
        }
    }

    /// Push local tasks to the desktop server.
    func pushTasks(_ tasks: [TaskItem]) async throws -> SyncPushResponseDTO {
        guard let base = serverURL else {
            throw SyncError.notConfigured
        }

        let fallbackDeviceId = await MainActor.run {
            UIDevice.current.identifierForVendor?.uuidString ?? "unknown-ios"
        }
        let deviceId = UserDefaults.standard.string(forKey: "seqra.deviceId") ?? fallbackDeviceId
        let pendingTasks = Self.pendingTasks(from: tasks)
        let dtos = pendingTasks.map { ServerTaskDTO.from($0) }

        let body: [String: Any] = [
            "tasks": dtos,
            "deviceId": deviceId,
            "userId": "local_user",
            "platform": "ios",
        ]

        let url = URL(string: base + "/api/v1/sync/push")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await urlSession.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw SyncError.unreachable
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw SyncError.serverError(httpResponse.statusCode)
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ok = json["ok"] as? Bool, ok == true,
              let resultData = json["data"] as? [String: Any] else {
            throw SyncError.invalidResponse
        }

        let decoder = JSONDecoder()
        let dtoData = try JSONSerialization.data(withJSONObject: resultData)
        return try decoder.decode(SyncPushResponseDTO.self, from: dtoData)
    }

    /// Merge remote tasks into local storage.
    func mergeRemoteTasks(_ remoteTasks: [TaskItem], into context: ModelContext) -> SyncMergeReport {
        let descriptor = FetchDescriptor<TaskItem>()
        guard let localTasks = try? context.fetch(descriptor) else { return SyncMergeReport() }
        let localMap = Dictionary(localTasks.map { ($0.id, $0) }, uniquingKeysWith: { _, incoming in incoming })
        var report = SyncMergeReport()

        for remote in remoteTasks {
            if let local = localMap[remote.id] {
                if shouldPreserveLocalTask(local, over: remote) {
                    report.preservedLocal += 1
                    continue
                }
                local.apply(remote, syncedAt: Date())
                report.updated += 1
            } else {
                remote.lastSyncedAt = Date()
                context.insert(remote)
                report.inserted += 1
            }
        }
        try? context.save()
        report.visibleLocal = ((try? context.fetch(descriptor)) ?? []).filter { $0.deletedAt == nil }.count
        return report
    }

    func replaceLocalTasksFromDesktop(_ remoteTasks: [TaskItem], into context: ModelContext) -> SyncMergeReport {
        let descriptor = FetchDescriptor<TaskItem>()
        let localTasks = (try? context.fetch(descriptor)) ?? []

        for task in localTasks {
            context.delete(task)
        }
        try? context.save()

        let now = Date()
        var report = SyncMergeReport()
        for remote in remoteTasks {
            remote.lastSyncedAt = now
            context.insert(remote)
            report.inserted += 1
        }

        try? context.save()
        let fetchedVisibleCount = ((try? context.fetch(descriptor)) ?? []).filter { $0.deletedAt == nil }.count
        let remoteVisibleCount = remoteTasks.filter { $0.deletedAt == nil }.count
        report.visibleLocal = max(fetchedVisibleCount, remoteVisibleCount)
        return report
    }

    private func shouldPreserveLocalTask(_ local: TaskItem, over remote: TaskItem) -> Bool {
        guard local.syncStatus != .synced, local.updatedAt > remote.updatedAt else {
            return false
        }

        // Manual pull treats the desktop as the visible source of truth. Keep local drafts
        // and edits, but do not let stale phone-side tombstones hide desktop-visible tasks.
        if local.syncStatus == .pendingDelete && remote.deletedAt == nil {
            return false
        }

        return true
    }

    func applyPushResult(_ result: SyncPushResponseDTO, to context: ModelContext) {
        let descriptor = FetchDescriptor<TaskItem>()
        guard let localTasks = try? context.fetch(descriptor) else { return }
        let localMap = Dictionary(localTasks.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { _, incoming in incoming })
        let now = Date()

        for item in result.accepted {
            guard let task = localMap[item.id] else { continue }
            if let serverTask = item.task {
                task.apply(serverTask.toTaskItem(), syncedAt: now)
            } else {
                if let version = item.version {
                    task.version = version
                }
                task.syncStatus = .synced
                task.lastSyncedAt = now
                task.updatedAt = now
            }
        }

        for item in result.rejected where Self.isRejectedConflict(item) {
            guard let task = localMap[item.id] else { continue }
            if let serverTask = item.task?.toTaskItem() {
                task.conflictRemoteSnapshot = TaskConflictSnapshot(task: serverTask)
            }
            task.syncStatus = .conflict
            if let serverVersion = item.serverVersion {
                task.version = serverVersion
            }
        }

        try? context.save()
    }

    private static func isRejectedConflict(_ item: SyncPushItemDTO) -> Bool {
        let reason = item.reason?.lowercased()
        let status = item.status?.lowercased()
        return reason == "version_conflict"
            || reason == "conflict"
            || status == "version_conflict"
            || status == "conflict"
            || (item.clientVersion != nil && item.serverVersion != nil)
    }

    @MainActor
    static func pendingTasks(from tasks: [TaskItem]) -> [TaskItem] {
        tasks.filter(Self.needsPush)
    }

    @MainActor
    static func needsPush(_ task: TaskItem) -> Bool {
        if task.syncStatus != .synced || task.lastSyncedAt == nil {
            return true
        }

        guard let lastSyncedAt = task.lastSyncedAt else {
            return true
        }

        return task.updatedAt > lastSyncedAt
    }
}

enum SyncError: LocalizedError {
    case notConfigured
    case unreachable
    case serverError(Int)
    case invalidResponse
    case dailyPlacementMappingPending

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "未配对。请先扫描桌面端二维码完成配对。"
        case .unreachable:
            return "无法连接服务器。请确认 iPhone 和电脑在同一 Wi-Fi，且电脑端服务已启动。"
        case .serverError(let code):
            return "服务器返回错误 (\(code))。"
        case .invalidResponse:
            return "服务器返回数据格式异常。"
        case .dailyPlacementMappingPending:
            return "今日任务排序还未完成同步，请稍后重试推送。"
        }
    }
}

// MARK: - DTO Mapping

extension ServerTaskDTO {
    private static let timestampFormatter = ISO8601DateFormatter()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func parseDay(_ value: String) -> Date? {
        if let day = dayFormatter.date(from: value) {
            return day
        }
        return timestampFormatter.date(from: value)
    }

    private static func dayString(from date: Date) -> String {
        dayFormatter.string(from: date)
    }

    func toTaskItem() -> TaskItem {
        return TaskItem(
            id: UUID(uuidString: id) ?? UUID(),
            title: title,
            module: module,
            owner: owner_name,
            priority: TaskPriority(rawValue: priority) ?? .medium,
            status: TaskStatus(rawValue: status) ?? .todo,
            noteColorRaw: note_color ?? "paper",
            note: description ?? "",
            startDate: Self.parseDay(start_date) ?? Date(),
            dueDate: Self.parseDay(due_date) ?? Date(),
            createdAt: created_at.flatMap { Self.timestampFormatter.date(from: $0) } ?? Date(),
            updatedAt: updated_at.flatMap { Self.timestampFormatter.date(from: $0) } ?? Date(),
            deletedAt: deleted_at.flatMap { Self.timestampFormatter.date(from: $0) },
            sortOrder: sort_order ?? 0,
            version: version ?? 1,
            syncStatus: TaskSyncStatus(rawValue: sync_status ?? "") ?? .synced,
            lastModifiedBy: last_modified_by ?? "desktop",
            lastSyncedAt: Date()
        )
    }

    static func from(_ task: TaskItem) -> [String: Any] {
        if let deletedAt = task.deletedAt {
            return [
                "id": task.id.uuidString,
                "deleted_at": timestampFormatter.string(from: deletedAt),
                "updated_at": timestampFormatter.string(from: task.updatedAt),
                "version": task.version,
                "last_modified_by": task.lastModifiedBy,
                "sync_status": task.syncStatus.rawValue,
            ]
        }

        let dto: [String: Any] = [
            "id": task.id.uuidString,
            "title": task.title,
            "description": task.note,
            "module": task.module,
            "status": task.status.rawValue,
            "priority": task.priority.rawValue,
            "owner_id": "local_user",
            "owner_name": task.owner,
            "start_date": dayString(from: task.startDate),
            "due_date": dayString(from: task.dueDate),
            "created_at": timestampFormatter.string(from: task.createdAt),
            "updated_at": timestampFormatter.string(from: task.updatedAt),
            "deleted_at": NSNull(),
            "version": task.version,
            "last_modified_by": task.lastModifiedBy,
            "sync_status": task.syncStatus.rawValue,
        ]
        return dto
    }
}
