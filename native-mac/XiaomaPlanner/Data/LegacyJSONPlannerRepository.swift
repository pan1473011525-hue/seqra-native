import Foundation

final class LegacyJSONPlannerRepository: PlannerRepository {
    private let fileManager: FileManager
    let dataFileURL: URL
    private let defaultModules = ["内容生产", "客户交付", "效率工具", "运营管理", "个人事务"]

    init(
        dataFileURL: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        self.dataFileURL = dataFileURL ?? Self.defaultDataFileURL
    }

    static var defaultDataFileURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("小马排期", isDirectory: true)
            .appendingPathComponent("native-planner.json")
    }

    var hasLegacyFile: Bool {
        fileManager.fileExists(atPath: dataFileURL.path)
    }

    func loadTasks() throws -> [PlannerTask] {
        try loadData().tasks
    }

    func loadModules() throws -> [String] {
        let data = try loadData()
        return unique(data.modules + data.tasks.map(\.module) + defaultModules)
    }

    func saveTask(_ task: PlannerTask) throws {
        var data = try loadData()
        if let index = data.tasks.firstIndex(where: { $0.id == task.id }) {
            data.tasks[index] = task
        } else {
            data.tasks.append(task)
        }
        data.modules = unique(data.modules + [task.module])
        try saveData(data)
    }

    func saveTasks(_ tasks: [PlannerTask]) throws {
        var data = try loadData()
        data.tasks = tasks
        data.modules = unique(data.modules + tasks.map(\.module))
        try saveData(data)
    }

    func deleteTask(id: UUID) throws {
        var data = try loadData()
        guard let index = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        data.tasks[index].deletedAt = Date().startOfDay
        try saveData(data)
    }

    func saveModules(_ modules: [String]) throws {
        var data = try loadData()
        data.modules = unique(modules)
        try saveData(data)
    }

    func exportLegacyJSON() throws -> PlannerData {
        try loadData()
    }

    func importLegacyJSON(_ data: PlannerData) throws {
        try saveData(
            PlannerData(
                tasks: data.tasks,
                modules: unique(data.modules + data.tasks.map(\.module) + defaultModules)
            )
        )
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
            return PlannerData(tasks: [], modules: defaultModules)
        }
        return try loadData(from: dataFileURL)
    }

    private func loadData(from url: URL) throws -> PlannerData {
        let data = try Data(contentsOf: url)
        let decoded = try JSONDecoder.planner.decode(PlannerData.self, from: data)
        return PlannerData(
            tasks: decoded.tasks,
            modules: unique(decoded.modules + decoded.tasks.map(\.module) + defaultModules)
        )
    }

    private func saveData(_ data: PlannerData) throws {
        try fileManager.createDirectory(
            at: dataFileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoded = try JSONEncoder.planner.encode(data)
        try encoded.write(to: dataFileURL, options: .atomic)
    }

    private func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seen.insert($0).inserted }
    }
}
