import Foundation

// MARK: - Mutation Types

enum DailyPlacementMutationType: String, Codable {
    case add
    case remove
    case reorder
}

struct PendingDailyPlacementMutation: Codable, Identifiable, Hashable {
    var id: String
    var type: DailyPlacementMutationType
    var date: String
    var taskId: String?
    var placementId: String?
    var sortOrder: Int?
    var items: [ReorderItem]?    // for reorder: ordered id+sortOrder pairs
    var createdAt: Date

    var isLocal: Bool { placementId?.hasPrefix("local-") ?? true }

    struct ReorderItem: Codable, Hashable {
        var id: String
        var sortOrder: Int
    }
}

// MARK: - Mutation Store

final class DailyPlacementMutationStore {
    static let shared = DailyPlacementMutationStore()
    private let queue = DispatchQueue(label: "seqra.daily.mutations", attributes: .concurrent)

    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return dir.appendingPathComponent("seqra_daily_pending_mutations.json")
    }()

    // MARK: - Read

    func loadAll() -> [PendingDailyPlacementMutation] {
        queue.sync {
            guard FileManager.default.fileExists(atPath: fileURL.path),
                  let data = try? Data(contentsOf: fileURL),
                  !data.isEmpty else { return [] }
            do {
                return try JSONDecoder().decode([PendingDailyPlacementMutation].self, from: data)
            } catch {
                print("⚠️ [MutationStore] decode error: \(error)")
                return []
            }
        }
    }

    func mutations(for date: String) -> [PendingDailyPlacementMutation] {
        loadAll().filter { $0.date == date }
    }

    // MARK: - Write

    func append(_ mutation: PendingDailyPlacementMutation) {
        var all = loadAll()
        all.append(mutation)
        replaceAll(all)
    }

    func remove(id: String) {
        var all = loadAll()
        all.removeAll { $0.id == id }
        replaceAll(all)
    }

    func removeAll(ids: Set<String>) {
        var all = loadAll()
        all.removeAll { ids.contains($0.id) }
        replaceAll(all)
    }

    /// Replace the latest reorder mutation for a date (only keep one).
    func replaceReorder(_ mutation: PendingDailyPlacementMutation) {
        var all = loadAll()
        all.removeAll { $0.type == .reorder && $0.date == mutation.date }
        all.append(mutation)
        replaceAll(all)
    }

    func replaceAll(_ mutations: [PendingDailyPlacementMutation]) {
        queue.async(flags: .barrier) {
            do {
                let data = try JSONEncoder().encode(mutations)
                let tempURL = self.fileURL.appendingPathExtension("tmp")
                try data.write(to: tempURL, options: .noFileProtection)
                if FileManager.default.fileExists(atPath: self.fileURL.path) {
                    try FileManager.default.removeItem(at: self.fileURL)
                }
                try FileManager.default.moveItem(at: tempURL, to: self.fileURL)
            } catch {
                print("⚠️ [MutationStore] write error: \(error)")
                try? FileManager.default.removeItem(at: self.fileURL.appendingPathExtension("tmp"))
            }
        }
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

// MARK: - Placement Store Extension

extension DailyPlacementStore {

    func effectivePlacements(for date: String) -> [DailyTaskPlacement] {
        let server = placements(for: date)
        let pending = DailyPlacementMutationStore.shared.mutations(for: date)

        var result = server

        // Apply pending removes
        let removedPlacementIds = Set(pending.filter { $0.type == .remove }.compactMap { $0.placementId })
        let removedTaskIds = Set(pending.filter { $0.type == .remove }.compactMap { $0.taskId })
        result.removeAll { removedPlacementIds.contains($0.id) || removedTaskIds.contains($0.taskId) }

        // Apply pending adds
        for m in pending where m.type == .add {
            if result.contains(where: { $0.taskId == m.taskId }) { continue }
            let local = DailyTaskPlacement(
                id: m.placementId ?? "local-\(UUID().uuidString)",
                date: m.date,
                taskId: m.taskId ?? "",
                sortOrder: m.sortOrder ?? (result.map(\.sortOrder).max() ?? 0) + 1,
                createdAt: m.createdAt,
                updatedAt: m.createdAt,
                deletedAt: nil
            )
            result.append(local)
        }

        // Apply pending reorder if present (matches by taskId)
        if let reorder = pending.first(where: { $0.type == .reorder }),
           let items = reorder.items {
            var reordered: [DailyTaskPlacement] = []
            var seen: Set<String> = []
            for item in items {
                if let placement = result.first(where: { $0.taskId == item.id }), !seen.contains(placement.taskId) {
                    var p = placement
                    p.sortOrder = item.sortOrder
                    reordered.append(p)
                    seen.insert(placement.taskId)
                }
            }
            for p in result where !seen.contains(p.taskId) {
                reordered.append(p)
            }
            return reordered
        }

        return result.sorted { $0.sortOrder < $1.sortOrder }
    }

    func activeTaskIds(for date: String) -> Set<String> {
        Set(effectivePlacements(for: date).map { $0.taskId })
    }
}
