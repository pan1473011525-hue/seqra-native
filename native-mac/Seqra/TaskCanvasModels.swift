import Foundation
import CoreGraphics

enum TaskCanvasItemType: String, Codable, CaseIterable {
    case text
    case image
}

struct TaskCanvasItem: Identifiable, Equatable, Codable {
    var id: UUID
    var taskId: UUID
    var itemType: TaskCanvasItemType
    var textContent: String?
    var imagePath: String?
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var zIndex: Int
    var rotation: Double
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
}

extension TaskCanvasItem {
    static func text(taskId: UUID, zIndex: Int) -> TaskCanvasItem {
        let now = Date()
        return TaskCanvasItem(
            id: UUID(),
            taskId: taskId,
            itemType: .text,
            textContent: "双击编辑文字",
            imagePath: nil,
            x: 160,
            y: 120,
            width: 260,
            height: 120,
            zIndex: zIndex,
            rotation: 0,
            createdAt: now,
            updatedAt: now,
            deletedAt: nil
        )
    }

    static func image(taskId: UUID, imagePath: String, size: CGSize, zIndex: Int) -> TaskCanvasItem {
        let now = Date()
        return TaskCanvasItem(
            id: UUID(),
            taskId: taskId,
            itemType: .image,
            textContent: nil,
            imagePath: imagePath,
            x: 180,
            y: 140,
            width: max(140, Double(size.width)),
            height: max(100, Double(size.height)),
            zIndex: zIndex,
            rotation: 0,
            createdAt: now,
            updatedAt: now,
            deletedAt: nil
        )
    }
}
