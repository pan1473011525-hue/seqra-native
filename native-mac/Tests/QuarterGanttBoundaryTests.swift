import Foundation
import XCTest

@MainActor
final class QuarterGanttBoundaryTests: XCTestCase {
    func testNinetyTwoDayQuartersRenderLastDayAndTodayMarker() async throws {
        for month in [7, 10] {
            let cycle = CycleDerivation.derive(mode: .quarter, anchor: try TestWorkspace.date(2026, month, 1))
            let lastDay = cycle.interval.end
            XCTAssertEqual(Calendar.planner.dateComponents([.day], from: cycle.interval.start, to: lastDay).day, 91)
            let columns = CycleGanttLayout.columns(for: cycle, today: lastDay)
            XCTAssertEqual(columns.count, 14)
            XCTAssertEqual(columns.first?.start, cycle.interval.start)
            XCTAssertEqual(columns.last?.start, lastDay)
            XCTAssertEqual(columns.last?.end, lastDay)
            XCTAssertEqual(columns.filter(\.containsToday).map(\.id), [13])
            var task = try TestWorkspace.task()
            task.start = lastDay
            task.end = lastDay
            let span = try XCTUnwrap(CycleGanttLayout.barSpan(for: task, in: columns))
            XCTAssertEqual(span.first, 13)
            XCTAssertEqual(span.last, 13)
        }
    }

    func testWeekMonthAndShortQuarterKeepTheirColumnRules() async throws {
        let anchor = try TestWorkspace.date(2026, 6, 15)
        let week = CycleDerivation.derive(mode: .week, anchor: anchor)
        let weekColumns = CycleGanttLayout.columns(for: week, today: anchor)
        XCTAssertEqual(weekColumns.count, 7)
        XCTAssertTrue(weekColumns.allSatisfy { $0.start == $0.end })
        let month = CycleDerivation.derive(mode: .month, anchor: anchor)
        let monthColumns = CycleGanttLayout.columns(for: month, today: anchor)
        XCTAssertEqual(monthColumns.first?.start, Calendar.planner.startOfPlannerWeek(for: month.interval.start))
        XCTAssertEqual(monthColumns.last?.end, month.interval.end)
        let quarter = CycleDerivation.derive(mode: .quarter, anchor: anchor)
        let quarterColumns = CycleGanttLayout.columns(for: quarter, today: anchor)
        XCTAssertEqual(quarterColumns.count, 13)
        XCTAssertEqual(quarterColumns.last?.end, quarter.interval.end)
    }
}
