import Foundation
import CoreGraphics

/// Space 的纯 UI 临时节点，不代表数据库字段或持久化关系。
struct SpaceNode: Identifiable, Equatable {
    let id: UUID
    let taskID: UUID
    var position: CGPoint
    var size: CGSize

    init(
        id: UUID = UUID(),
        taskID: UUID,
        position: CGPoint,
        size: CGSize = CGSize(width: 220, height: 116)
    ) {
        self.id = id
        self.taskID = taskID
        self.position = position
        self.size = size
    }
}
