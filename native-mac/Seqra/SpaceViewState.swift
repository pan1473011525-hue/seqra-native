import SwiftUI

enum SpaceLayoutMode: String, CaseIterable, Identifiable {
    case grid

    var id: String { rawValue }
}

/// Space 页面会话级临时视觉状态。
///
/// 这里只管理节点位置、尺寸、选择和布局视图状态，不持有 Task 数据，
/// 不访问 SQLite、Repository，也不参与 Server / Sync。
@MainActor
final class SpaceViewState: ObservableObject {
    @Published private(set) var nodes: [SpaceNode] = []
    @Published private(set) var selectedNodeID: UUID?
    @Published var layoutMode: SpaceLayoutMode = .grid
    @Published var zoomScale: CGFloat = 1

    func synchronize(taskIDs: [UUID]) {
        let validTaskIDs = Set(taskIDs)
        let existingByTaskID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.taskID, $0) })

        nodes = taskIDs.enumerated().map { index, taskID in
            existingByTaskID[taskID] ?? SpaceNode(
                taskID: taskID,
                position: defaultPosition(for: index)
            )
        }

        if let selectedNodeID,
           !nodes.contains(where: { $0.id == selectedNodeID }) {
            self.selectedNodeID = nil
        }

        if let selectedNodeID,
           let node = nodes.first(where: { $0.id == selectedNodeID }),
           !validTaskIDs.contains(node.taskID) {
            self.selectedNodeID = nil
        }
    }

    func selectNode(_ nodeID: UUID?) {
        selectedNodeID = nodeID
    }

    func moveNode(_ nodeID: UUID, by translation: CGSize) {
        guard let index = nodes.firstIndex(where: { $0.id == nodeID }) else { return }
        nodes[index].position.x += translation.width / zoomScale
        nodes[index].position.y += translation.height / zoomScale
    }

    func arrangeLayout() {
        nodes = nodes.enumerated().map { index, node in
            var arrangedNode = node
            arrangedNode.position = defaultPosition(for: index)
            return arrangedNode
        }
    }

    func zoomIn() {
        zoomScale = min(1.3, zoomScale + 0.1)
    }

    func zoomOut() {
        zoomScale = max(0.7, zoomScale - 0.1)
    }

    func resetZoom() {
        zoomScale = 1
    }

    func resetLayout() {
        arrangeLayout()
        resetZoom()
    }

    private func defaultPosition(for index: Int) -> CGPoint {
        let column = index % 2
        let row = index / 2
        return CGPoint(
            x: 140 + CGFloat(column) * 260,
            y: 86 + CGFloat(row) * 150
        )
    }
}
