import Foundation
import SwiftUI

enum SeqraRoute: String, CaseIterable, Identifiable {
    case today
    case cycle
    case task
    case space
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "今日"
        case .cycle: return "周期"
        case .task: return "任务"
        case .space: return "空间"
        case .settings: return "设置"
        }
    }

    var systemImage: String {
        switch self {
        case .today: return "sun.max"
        case .cycle: return "calendar"
        case .task: return "checklist"
        case .space: return "square.grid.2x2"
        case .settings: return "gearshape"
        }
    }
}

enum SeqraTodaySubpage: String {
    case dashboard
    case dailyBoard
    case summary
}

@MainActor
final class AppState: ObservableObject {
    @Published var route: SeqraRoute = .today
    @Published var selectedTask: PlannerTask?
    @Published var selectedCycle = CycleSelection(type: .week, referenceDate: Date())
    @Published var currentCycleMode: PlannerViewMode
    @Published var currentCycleDate: Date = Date().startOfDay
    @Published var isContextPanelVisible = true
    @Published var todaySubpage: SeqraTodaySubpage = .dashboard

    init() {
        let startupFocus = AppSettings.startupFocus
        currentCycleMode = startupFocus == .all ? .all : AppSettings.defaultViewMode
    }

    func selectTask(_ task: PlannerTask) {
        selectedTask = task
        isContextPanelVisible = true
    }

    func clearTaskSelection() {
        selectedTask = nil
    }

    func navigate(to route: SeqraRoute) {
        self.route = route
        clearTaskSelection()
        isContextPanelVisible = route != .settings
        if route == .today {
            todaySubpage = .dashboard
        }
    }
}
