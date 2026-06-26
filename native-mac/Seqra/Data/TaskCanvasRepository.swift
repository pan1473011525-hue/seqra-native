import Foundation

protocol TaskCanvasRepository {
    func loadItems(taskId: UUID) throws -> [TaskCanvasItem]
    func saveItem(_ item: TaskCanvasItem) throws
    func updateItems(_ items: [TaskCanvasItem]) throws
    func deleteItem(id: UUID) throws
}

struct DisabledTaskCanvasRepository: TaskCanvasRepository {
    let error: Error

    func loadItems(taskId: UUID) throws -> [TaskCanvasItem] {
        throw error
    }

    func saveItem(_ item: TaskCanvasItem) throws {
        throw error
    }

    func updateItems(_ items: [TaskCanvasItem]) throws {
        throw error
    }

    func deleteItem(id: UUID) throws {
        throw error
    }
}
