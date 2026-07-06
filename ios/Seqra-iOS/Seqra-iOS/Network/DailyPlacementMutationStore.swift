import Foundation

// MARK: - Mutation Types

enum DailyPlacementMutationType: String, Codable {
    case add
    case remove
}

struct PendingDailyPlacementMutation: Codable, Identifiable, Hashable {
    var id: String
    var type: DailyPlacementMutationType
    var date: String          // yyyy-MM-dd
    var taskId: String?       // for add & remove
    var placementId: String?  // server placement id for remove, local-xxx for add
    var sortOrder: Int?
    var createdAt: Date

    var isLocal: Bool { placementId?.hasPrefix("local-") ?? true }
}

// MARK: - Mutation Store

/// Persists pending daily placement mutations as a separate JSON file.
/// Used for offline-first write: mutations survive app restarts and are
/// flushed to the Mac/server when connectivity is available.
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

// MARK: - Placement Store Extension (local merge)

extension DailyPlacementStore {

    /// Returns placements for a date, merged with local pending mutations.
    /// Server data is the baseline; pending add/remove overlay on top.
    func effectivePlacements(for date: String) -> [DailyTaskPlacement] {
        let server = placements(for: date)
        let pending = DailyPlacementMutationStore.shared.mutations(for: date)

        var result = server

        // Apply pending removes
        let removedPlacementIds = Set(pending.filter { $0.type == .remove }.compactMap { $0.placementId })
        let removedTaskIds = Set(pending.filter { $0.type == .remove }.compactMap { $0.taskId })
        result.removeAll { removedPlacementIds.contains($0.id) || removedTaskIds.contains($0.taskId) }

        // Apply pending adds (generate local placements)
        for m in pending where m.type == .add {
            // Skip if already present (dedup by date+taskId)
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

        return result.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// Returns the set of taskIds that are currently active (server + pending adds, minus removes).
    func activeTaskIds(for date: String) -> Set<String> {
        Set(effectivePlacements(for: date).map { $0.taskId })
    }
}
