import Foundation

/// Week helpers that respect the user's "week starts on" setting.
struct TrainingStats {
    var calendar: Calendar

    init(firstWeekday: Int = 2) {
        var cal = Calendar.current
        cal.firstWeekday = firstWeekday
        self.calendar = cal
    }

    func weekInterval(containing date: Date) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: date, duration: 7 * 86_400)
    }

    func weekStart(_ date: Date) -> Date { weekInterval(containing: date).start }

    func shiftWeek(_ date: Date, by weeks: Int) -> Date {
        calendar.date(byAdding: .weekOfYear, value: weeks, to: weekStart(date)) ?? date
    }

    /// The seven days of the week containing `date`, in calendar order.
    func days(ofWeekContaining date: Date) -> [Date] {
        let start = weekStart(date)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// Weekdays (1 = Sunday … 7 = Saturday) in display order.
    var orderedWeekdays: [Int] { (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 } }
}
