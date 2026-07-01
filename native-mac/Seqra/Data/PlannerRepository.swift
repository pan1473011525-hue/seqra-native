import Foundation

protocol PlannerRepository {
    func loadTasks() throws -> [PlannerTask]
    func loadTasksChangedSince(_ date: Date) throws -> [PlannerTask]
    func changeToken() throws -> String
    func loadModules() throws -> [String]

    func saveTask(_ task: PlannerTask) throws
    func saveTasks(_ tasks: [PlannerTask]) throws
    func deleteTask(id: UUID) throws

    func saveModules(_ modules: [String]) throws
    func exportLegacyJSON() throws -> PlannerData
    func exportLegacyJSON(to url: URL) throws
    func importLegacyJSON(_ data: PlannerData) throws
    func importLegacyJSON(from url: URL) throws
}

extension PlannerRepository {
    func changeToken() throws -> String {
        let tasks = try loadTasks()
        let latestUpdate = tasks.map(\.updatedAt).max()?.timeIntervalSince1970 ?? 0
        let latestDelete = tasks.compactMap(\.deletedAt).max()?.timeIntervalSince1970 ?? 0
        let latestVersion = tasks.map(\.version).max() ?? 0
        return "\(tasks.count)|\(latestUpdate)|\(latestDelete)|\(latestVersion)"
    }

    func loadTasksChangedSince(_ date: Date) throws -> [PlannerTask] {
        try loadTasks().filter { $0.updatedAt >= date }
    }

    func exportLegacyJSON(to url: URL) throws {
        let data = try JSONEncoder.planner.encode(try exportLegacyJSON())
        try data.write(to: url, options: .atomic)
    }

    func importLegacyJSON(_ data: PlannerData) throws {
        try saveModules(data.modules)
        try saveTasks(data.tasks)
    }

    func importLegacyJSON(from url: URL) throws {
        let data = try Data(contentsOf: url)
        let decoded = try JSONDecoder.planner.decode(PlannerData.self, from: data)
        try importLegacyJSON(decoded)
    }
}
