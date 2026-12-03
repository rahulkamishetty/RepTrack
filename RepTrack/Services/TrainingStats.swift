import Foundation

/// Week / streak / comparison calculations over completed workouts.
struct TrainingStats {
    var calendar: Calendar

    init(firstWeekday: Int = 2) {
        var cal = Calendar.current
        cal.firstWeekday = firstWeekday
        self.calendar = cal
    }

    // MARK: Weeks

    func weekInterval(containing date: Date) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: date, duration: 7 * 86_400)
    }

    func weekStart(_ date: Date) -> Date { weekInterval(containing: date).start }

    func shiftWeek(_ date: Date, by weeks: Int) -> Date {
        calendar.date(byAdding: .weekOfYear, value: weeks, to: weekStart(date)) ?? date
    }

    /// The days of the week containing `date`, in calendar order.
    func days(ofWeekContaining date: Date) -> [Date] {
        let start = weekStart(date)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    func sessions(_ sessions: [WorkoutSession], in interval: DateInterval) -> [WorkoutSession] {
        sessions.filter { $0.isCompleted && interval.contains($0.startedAt) && $0.startedAt < interval.end }
    }

    // MARK: Volume & muscles

    func volume(of sessions: [WorkoutSession]) -> Double {
        sessions.flatMap(HistoryIndex.performances(in:)).reduce(0) { $0 + $1.volume }
    }

    func workingSetCount(of sessions: [WorkoutSession]) -> Int {
        sessions.flatMap(HistoryIndex.performances(in:)).reduce(0) { $0 + $1.workSets.count }
    }

    /// Completed working sets per muscle. The primary muscle gets 1 per set; each secondary muscle 0.5.
    func muscleSetCounts(_ sessions: [WorkoutSession]) -> [MuscleGroup: Double] {
        var counts: [MuscleGroup: Double] = [:]
        for s in sessions where s.isCompleted {
            for we in s.orderedExercises where !we.isSkipped {
                guard let ex = we.exercise else { continue }
                let n = Double(we.completedWorkingSets.count)
                guard n > 0 else { continue }
                counts[ex.primaryMuscle, default: 0] += n
                for m in ex.secondaryMuscles where m != ex.primaryMuscle { counts[m, default: 0] += n * 0.5 }
            }
        }
        return counts
    }

    // MARK: Streaks

    /// Consecutive weeks meeting the weekly target. The current week counts once it is met, and
    /// never breaks the streak while still in progress.
    func weekStreak(_ sessions: [WorkoutSession], target: Int, now: Date = .now) -> (current: Int, longest: Int) {
        let done = sessions.filter(\.isCompleted)
        guard target > 0, let first = done.map(\.startedAt).min() else { return (0, 0) }
        var perWeek: [Date: Int] = [:]
        for s in done { perWeek[weekStart(s.startedAt), default: 0] += 1 }

        let thisWeek = weekStart(now)
        var week = weekStart(first)
        var run = 0, longest = 0
        var currentRunAtLastCompleteWeek = 0
        while week <= thisWeek {
            let met = (perWeek[week] ?? 0) >= target
            if week == thisWeek {
                if met { run += 1 }
                longest = max(longest, run)
                return (met ? run : currentRunAtLastCompleteWeek, longest)
            }
            run = met ? run + 1 : 0
            longest = max(longest, run)
            currentRunAtLastCompleteWeek = run
            week = shiftWeek(week, by: 1)
        }
        return (run, longest)
    }

    // MARK: Week summary

    struct WeekSummary {
        var interval: DateInterval
        var workouts: Int
        var workingSets: Int
        var volume: Double
        var totalDuration: TimeInterval
        var muscles: [MuscleGroup: Double]
        var records: [PersonalRecordEvent]
    }

    func summary(of all: [WorkoutSession], week date: Date, records: [PersonalRecordEvent]) -> WeekSummary {
        let interval = weekInterval(containing: date)
        let inWeek = sessions(all, in: interval)
        return WeekSummary(
            interval: interval,
            workouts: inWeek.count,
            workingSets: workingSetCount(of: inWeek),
            volume: volume(of: inWeek),
            totalDuration: inWeek.reduce(0) { $0 + $1.duration() },
            muscles: muscleSetCounts(inWeek),
            records: records.filter { interval.contains($0.date) })
    }

    // MARK: Week vs week comparison

    struct ExerciseWeek: Hashable {
        var topSet: PerformedSet?
        var volume: Double
        var oneRepMax: Double?
        var workSets: Int
        var totalReps: Int
        var longestHold: Int
    }

    struct ComparisonRow: Identifiable, Hashable {
        var id: String { name }
        var name: String
        var kind: ExerciseKind
        var a: ExerciseWeek?
        var b: ExerciseWeek?

        /// Change in the key load for the exercise, nil when either side is missing.
        var weightChange: Double? {
            guard kind != .duration, let wa = a?.topSet?.weight, let wb = b?.topSet?.weight else { return nil }
            if kind == .assisted { return StrengthMath.percentChange(from: wa, to: wb).map { -$0 } }
            return StrengthMath.percentChange(from: wa, to: wb)
        }
        var volumeChange: Double? { StrengthMath.percentChange(from: a?.volume, to: b?.volume) }
        var oneRepMaxChange: Double? { StrengthMath.percentChange(from: a?.oneRepMax, to: b?.oneRepMax) }
        var repsChange: Int? {
            guard let ra = a?.totalReps, let rb = b?.totalReps else { return nil }
            return rb - ra
        }
    }

    func compare(_ all: [WorkoutSession], weekA: Date, weekB: Date) -> [ComparisonRow] {
        func collect(_ date: Date) -> [String: (ExerciseKind, ExerciseWeek)] {
            let perfs = sessions(all, in: weekInterval(containing: date)).flatMap(HistoryIndex.performances(in:))
            var grouped: [String: [ExercisePerformance]] = [:]
            for p in perfs { grouped[p.exerciseName, default: []].append(p) }
            return grouped.mapValues { list in
                let kind = list[0].kind
                let sets = list.flatMap(\.sets)
                return (kind, ExerciseWeek(
                    topSet: StrengthMath.topSet(of: sets, kind: kind),
                    volume: list.reduce(0) { $0 + $1.volume },
                    oneRepMax: StrengthMath.bestOneRepMax(of: sets, kind: kind),
                    workSets: list.reduce(0) { $0 + $1.workSets.count },
                    totalReps: list.reduce(0) { $0 + $1.totalReps },
                    longestHold: list.map(\.longestHold).max() ?? 0))
            }
        }
        let a = collect(weekA), b = collect(weekB)
        return Set(a.keys).union(b.keys).sorted().map { name in
            ComparisonRow(name: name, kind: (b[name] ?? a[name])!.0, a: a[name]?.1, b: b[name]?.1)
        }
    }
}
