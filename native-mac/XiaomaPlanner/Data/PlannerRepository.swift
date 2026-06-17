import Foundation

protocol PlannerRepository {
    func loadTasks() throws -> [PlannerTask]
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
