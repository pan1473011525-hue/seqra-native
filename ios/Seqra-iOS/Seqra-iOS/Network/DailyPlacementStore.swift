import Foundation

// MARK: - Daily Placement Store

/// Persists `DailyTaskPlacement` as a JSON file, separate from SwiftData.
/// Used for read-only sync from Mac until the SwiftData migration path is resolved.
final class DailyPlacementStore {
    static let shared = DailyPlacementStore()

    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return dir.appendingPathComponent("seqra_daily_placements.json")
    }()

    // MARK: - Read

    func loadAll() -> [DailyTaskPlacement] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        do {
            return try JSONDecoder().decode([DailyTaskPlacement].self, from: data)
        } catch {
            print("⚠️ [DailyPlacementStore] decode error: \(error)")
            return []
        }
    }

    func placements(for date: String) -> [DailyTaskPlacement] {
        loadAll()
            .filter { $0.date == date && $0.deletedAt == nil }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    // MARK: - Write

    func replaceAll(_ placements: [DailyTaskPlacement]) {
        do {
            let data = try JSONEncoder().encode(placements)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("⚠️ [DailyPlacementStore] write error: \(error)")
        }
    }
}

// MARK: - Server Placement DTO

/// Mirrors the Mac server's `daily_task_placements` JSON row.
/// Keys are snake_case to match the server response.
struct ServerDailyPlacementDTO: Codable {
    var id: String
    var date: String
    var task_id: String
    var sort_order: Int?
    var created_at: String?
    var updated_at: String?
    var deleted_at: String?

    func toPlacement() -> DailyTaskPlacement {
        DailyTaskPlacement(
            id: id,
            date: date,
            taskId: task_id,
            sortOrder: sort_order ?? 0,
            createdAt: parseISO(created_at) ?? Date(),
            updatedAt: parseISO(updated_at) ?? Date(),
            deletedAt: parseISO(deleted_at)
        )
    }

    private func parseISO(_ value: String?) -> Date? {
        guard let value else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }
}
