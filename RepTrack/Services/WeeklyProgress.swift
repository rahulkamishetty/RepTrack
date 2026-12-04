import Foundation

/// Week-by-week best weight for one exercise.
struct ExerciseTrend: Identifiable {
    struct Week: Identifiable {
        var id: Date { start }
        let start: Date
        /// Best weight that week (or best reps, for exercises logged without weight).
        let best: Double
        let sets: [PerformedSet]
    }

    let id: UUID
    let name: String
    let dayName: String
    /// False for bodyweight-style exercises, where progress is measured in reps.
    let usesWeight: Bool
    /// Weeks with data, oldest first.
    let weeks: [Week]

    var latest: Week? { weeks.last }
    var previous: Week? { weeks.dropLast().last }

    /// Latest week vs the previous week it was done. nil with only one week of data.
    var change: Double? {
        guard let latest, let previous else { return nil }
        return latest.best - previous.best
    }

    /// First shown week vs latest.
    var totalChange: Double? {
        guard weeks.count > 1, let first = weeks.first, let latest else { return nil }
        return latest.best - first.best
    }

    enum Status { case heavier, same, lighter, new }

    var status: Status {
        guard let change else { return .new }
        return change > 0.001 ? .heavier : change < -0.001 ? .lighter : .same
    }
}

enum WeeklyProgress {
    /// Trends for every exercise logged in the last `weeks` weeks, most recently trained first.
    static func trends(from sessions: [WorkoutSession], stats: TrainingStats, weeks: Int = 8,
                       now: Date = .now) -> [ExerciseTrend] {
        let from = stats.shiftWeek(now, by: -(weeks - 1))
        let perfs = sessions.filter(\.isCompleted).flatMap(HistoryIndex.performances(in:))
        return trends(from: perfs, stats: stats, since: from)
    }

    static func trends(from performances: [ExercisePerformance], stats: TrainingStats, since: Date) -> [ExerciseTrend] {
        let grouped = Dictionary(grouping: performances.filter { $0.date >= since && $0.exerciseID != nil }) { $0.exerciseID! }
        return grouped.map { id, perfs -> ExerciseTrend in
            let sorted = perfs.sorted { $0.date < $1.date }
            let usesWeight = sorted.contains(where: \.usesWeight)
            let byWeek = Dictionary(grouping: sorted) { stats.weekStart($0.date) }
            let weeks = byWeek.keys.sorted().map { start -> ExerciseTrend.Week in
                let sets = byWeek[start]!.flatMap(\.workSets)
                let best = usesWeight ? (sets.map(\.weight).max() ?? 0) : Double(sets.map(\.reps).max() ?? 0)
                return .init(start: start, best: best, sets: sets)
            }
            return ExerciseTrend(id: id, name: sorted.last!.exerciseName, dayName: sorted.last!.dayName,
                                 usesWeight: usesWeight, weeks: weeks)
        }
        .sorted { ($0.latest?.start ?? .distantPast, $0.name) > ($1.latest?.start ?? .distantPast, $1.name) }
    }
}
