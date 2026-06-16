import Foundation

protocol PlannerRepository {
    func loadTasks() throws -> [PlannerTask]
    func loadModules() throws -> [String]

    func saveTask(_ task: PlannerTask) throws
    func saveTasks(_ tasks: [PlannerTask]) throws
    func deleteTask(id: UUID) throws

    func saveModules(_ modules: [String]) throws
    func exportLegacyJSON() throws -> PlannerData
    func importLegacyJSON(_ data: PlannerData) throws
}

extension PlannerRepository {
    func importLegacyJSON(_ data: PlannerData) throws {
        try saveModules(data.modules)
        try saveTasks(data.tasks)
    }
}

