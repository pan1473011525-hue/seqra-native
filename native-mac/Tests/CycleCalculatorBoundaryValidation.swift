import Foundation
import XCTest

@MainActor
final class CycleCalculatorBoundaryValidation: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .current
        return value
    }

    func testCycleBoundaries() async throws {
        let cases: [(CycleMode, Date, DateComponents, DateComponents)] = [
            (.week, try date(2026, 7, 13), components(2026, 7, 13), components(2026, 7, 19)),
            (.week, try date(2026, 7, 19), components(2026, 7, 13), components(2026, 7, 19)),
            (.month, try date(2026, 6, 30), components(2026, 6, 1), components(2026, 6, 30)),
            (.month, try date(2026, 12, 31), components(2026, 12, 1), components(2026, 12, 31)),
            (.quarter, try date(2026, 6, 30), components(2026, 4, 1), components(2026, 6, 30)),
            (.quarter, try date(2026, 7, 1), components(2026, 7, 1), components(2026, 9, 30))
        ]

        for (type, referenceDate, expectedStart, expectedEnd) in cases {
            let derived = CycleDerivation.derive(mode: type, anchor: referenceDate)
            let actualStart = calendar.dateComponents([.year, .month, .day], from: derived.interval.start)
            let actualEnd = calendar.dateComponents([.year, .month, .day], from: derived.interval.end)
            XCTAssertEqual(actualStart, expectedStart, "\(type.title) start boundary mismatch")
            XCTAssertEqual(actualEnd, expectedEnd, "\(type.title) end boundary mismatch")
        }

    }

    private func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try XCTUnwrap(calendar.date(from: components(year, month, day)))
    }

    private func components(_ year: Int, _ month: Int, _ day: Int) -> DateComponents {
        DateComponents(year: year, month: month, day: day)
    }
}
