import Foundation
import XCTest

@MainActor
final class CalendarRolloverTests: XCTestCase {
    func testSameDayActivationPreservesViewedDatesAndRolloverResetsBoth() async throws {
        let state = AppState()
        let today = state.realTodayDate
        let viewed = try XCTUnwrap(Calendar.planner.date(byAdding: .day, value: -4, to: today))
        state.todayDate = viewed
        state.cycleAnchorDate = viewed
        state.refreshCalendarDay(now: today.addingTimeInterval(3600))
        XCTAssertEqual(state.todayDate, viewed)
        XCTAssertEqual(state.cycleAnchorDate, viewed)
        let tomorrow = try XCTUnwrap(Calendar.planner.date(byAdding: .day, value: 1, to: today))
        state.refreshCalendarDay(now: tomorrow.addingTimeInterval(3600))
        XCTAssertEqual(state.realTodayDate, tomorrow)
        XCTAssertEqual(state.todayDate, tomorrow)
        XCTAssertEqual(state.cycleAnchorDate, tomorrow)
        print("PASS same-day activation preserves browsing; midnight/wake resets today and cycle together")
    }
}
