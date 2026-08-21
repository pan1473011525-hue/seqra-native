import Foundation

protocol DailyBoardRepository {
    func fetchDailyPlacements(date: Date) throws -> [DailyTaskPlacement]
    func mergeRemoteDailyPlacements(_ placements: [DailyTaskPlacement]) throws
    func fetchDailyTaskItems(date: Date) throws -> [DailyTaskItem]
    func addTaskToDailyBoard(taskId: String, date: Date) throws
    func addTasksToDailyBoard(taskIds: [String], date: Date) throws
    func removeTaskFromDailyBoard(taskId: String, date: Date) throws
    func updateDailyOrder(date: Date, orderedTaskIds: [String]) throws
}

struct DisabledDailyBoardRepository: DailyBoardRepository {
    let error: Error

    func fetchDailyPlacements(date: Date) throws -> [DailyTaskPlacement] {
        throw error
    }

    func mergeRemoteDailyPlacements(_ placements: [DailyTaskPlacement]) throws {
        throw error
    }

    func fetchDailyTaskItems(date: Date) throws -> [DailyTaskItem] {
        throw error
    }

    func addTaskToDailyBoard(taskId: String, date: Date) throws {
        throw error
    }

    func addTasksToDailyBoard(taskIds: [String], date: Date) throws {
        throw error
    }

    func removeTaskFromDailyBoard(taskId: String, date: Date) throws {
        throw error
    }

    func updateDailyOrder(date: Date, orderedTaskIds: [String]) throws {
        throw error
    }
}
