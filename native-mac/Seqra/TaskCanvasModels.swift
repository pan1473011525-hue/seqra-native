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
    var textFontSize: Double
    var textColor: String
    var textBold: Bool
    var textItalic: Bool
    var textAlignment: String
    var groupId: UUID?
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?

    init(id: UUID = UUID(),
         taskId: UUID,
         itemType: TaskCanvasItemType,
         textContent: String? = nil,
         imagePath: String? = nil,
         x: Double = 160,
         y: Double = 120,
         width: Double = 260,
         height: Double = 120,
         zIndex: Int = 0,
         rotation: Double = 0,
         textFontSize: Double = 17,
         textColor: String = "#1F1F1F",
         textBold: Bool = false,
         textItalic: Bool = false,
         textAlignment: String = "left",
         groupId: UUID? = nil,
         createdAt: Date = Date(),
         updatedAt: Date = Date(),
         deletedAt: Date? = nil) {
        self.id = id
        self.taskId = taskId
        self.itemType = itemType
        self.textContent = textContent
        self.imagePath = imagePath
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.zIndex = zIndex
        self.rotation = rotation
        self.textFontSize = textFontSize
        self.textColor = textColor
        self.textBold = textBold
        self.textItalic = textItalic
        self.textAlignment = textAlignment
        self.groupId = groupId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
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
