import Foundation

final class LegacyJSONPlannerRepository: PlannerRepository {
    private let fileManager: FileManager
    let dataFileURL: URL

    init(
        dataFileURL: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        self.dataFileURL = dataFileURL ?? Self.defaultDataFileURL
    }

    static var defaultDataFileURL: URL {
        AppBrand.supportDirectoryURL
            .appendingPathComponent(AppBrand.legacyJSONFileName)
    }

    var hasLegacyFile: Bool {
        fileManager.fileExists(atPath: dataFileURL.path)
    }

    func loadTasks() throws -> [PlannerTask] {
        try loadData().tasks
    }

    func loadModules() throws -> [String] {
        []
    }

    func saveTask(_ task: PlannerTask) throws {
        var data = try loadData()
        if let index = data.tasks.firstIndex(where: { $0.id == task.id }) {
            data.tasks[index] = task
        } else {
            data.tasks.append(task)
        }
        try saveData(data)
    }

    func saveTasks(_ tasks: [PlannerTask]) throws {
        var data = try loadData()
        data.tasks = tasks
        try saveData(data)
    }

    func deleteTask(id: UUID) throws {
        var data = try loadData()
        guard let index = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        data.tasks[index].deletedAt = Date().startOfDay
        try saveData(data)
    }

    func saveModules(_ modules: [String]) throws {
        // No-op: Seqra 2.0 does not persist string-based modules.
    }

    func exportLegacyJSON() throws -> PlannerData {
        try loadData()
    }

    func importLegacyJSON(_ data: PlannerData) throws {
        try saveData(data)
    }

    func importLegacyJSON(from url: URL) throws {
        let data = try loadData(from: url)
        try importLegacyJSON(data)
    }

    func exportLegacyJSON(to url: URL) throws {
        let data = try JSONEncoder.planner.encode(try exportLegacyJSON())
        try data.write(to: url, options: .atomic)
    }

    private func loadData() throws -> PlannerData {
        guard fileManager.fileExists(atPath: dataFileURL.path) else {
            return PlannerData(tasks: [])
        }
        return try loadData(from: dataFileURL)
    }

    private func loadData(from url: URL) throws -> PlannerData {
        let data = try Data(contentsOf: url)
        return try JSONDecoder.planner.decode(PlannerData.self, from: data)
    }

    private func saveData(_ data: PlannerData) throws {
        try fileManager.createDirectory(
            at: dataFileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoded = try JSONEncoder.planner.encode(data)
        try encoded.write(to: dataFileURL, options: .atomic)
    }
}
