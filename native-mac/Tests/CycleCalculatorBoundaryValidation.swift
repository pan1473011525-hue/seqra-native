import Foundation

extension Date {
    var startOfDay: Date {
        Calendar(identifier: .gregorian).startOfDay(for: self)
    }
}

@main
struct CycleCalculatorBoundaryValidation {
    private static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = .current
        return value
    }

    static func main() {
        let cases: [(CycleType, Date, DateComponents, DateComponents)] = [
            (.week, date(2026, 7, 13), components(2026, 7, 13), components(2026, 7, 19)),
            (.week, date(2026, 7, 19), components(2026, 7, 13), components(2026, 7, 19)),
            (.month, date(2026, 6, 30), components(2026, 6, 1), components(2026, 6, 30)),
            (.month, date(2026, 12, 31), components(2026, 12, 1), components(2026, 12, 31)),
            (.quarter, date(2026, 6, 30), components(2026, 4, 1), components(2026, 6, 30)),
            (.quarter, date(2026, 7, 1), components(2026, 7, 1), components(2026, 9, 30)),
            (.halfYear, date(2026, 6, 30), components(2026, 1, 1), components(2026, 6, 30)),
            (.halfYear, date(2026, 7, 1), components(2026, 7, 1), components(2026, 12, 31)),
            (.year, date(2026, 12, 31), components(2026, 1, 1), components(2026, 12, 31)),
            (.year, date(2026, 1, 1), components(2026, 1, 1), components(2026, 12, 31))
        ]

        for (type, referenceDate, expectedStart, expectedEnd) in cases {
            let range = CycleCalculator.range(for: type, referenceDate: referenceDate)
            let actualStart = calendar.dateComponents([.year, .month, .day], from: range.lowerBound)
            let actualEnd = calendar.dateComponents([.year, .month, .day], from: range.upperBound)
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
