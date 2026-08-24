import Foundation

@main
struct CycleCalculatorBoundaryValidation {
    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .current
        return value
    }

    static func main() {
        let cases: [(CycleMode, Date, DateComponents, DateComponents)] = [
            (.week, date(2026, 7, 13), components(2026, 7, 13), components(2026, 7, 19)),
            (.week, date(2026, 7, 19), components(2026, 7, 13), components(2026, 7, 19)),
            (.month, date(2026, 6, 30), components(2026, 6, 1), components(2026, 6, 30)),
            (.month, date(2026, 12, 31), components(2026, 12, 1), components(2026, 12, 31)),
            (.quarter, date(2026, 6, 30), components(2026, 4, 1), components(2026, 6, 30)),
            (.quarter, date(2026, 7, 1), components(2026, 7, 1), components(2026, 9, 30))
        ]

        for (type, referenceDate, expectedStart, expectedEnd) in cases {
            let derived = CycleDerivation.derive(mode: type, anchor: referenceDate)
            let actualStart = calendar.dateComponents([.year, .month, .day], from: derived.interval.start)
            let actualEnd = calendar.dateComponents([.year, .month, .day], from: derived.interval.end)
            precondition(actualStart == expectedStart, "\(type.title) start boundary mismatch")
            precondition(actualEnd == expectedEnd, "\(type.title) end boundary mismatch")
        }

        print("CycleCalculator boundary validation passed: \(cases.count) cases")
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: components(year, month, day))!
    }

    private static func components(_ year: Int, _ month: Int, _ day: Int) -> DateComponents {
        DateComponents(year: year, month: month, day: day)
    }
}
