import Foundation

/// A single logged set, as a plain value (decoupled from SwiftData for testing).
struct PerformedSet: Hashable {
    var type: SetType
    var weight: Double
    var reps: Int
    var durationSeconds: Int = 0

    init(type: SetType = .working, weight: Double, reps: Int, durationSeconds: Int = 0) {
        self.type = type
        self.weight = weight
        self.reps = reps
        self.durationSeconds = durationSeconds
    }

    init(_ log: SetLog) {
        self.init(type: log.type, weight: log.weight, reps: log.reps, durationSeconds: log.durationSeconds)
    }
}

/// Everything that happened to one exercise in one workout.
struct ExercisePerformance: Identifiable, Hashable {
    var id: UUID = UUID()
    var sessionID: UUID
    var exerciseID: UUID?
    var exerciseName: String
    var dayName: String = ""
    var date: Date
    /// Completed sets only, in logged order.
    var sets: [PerformedSet]

    /// Sets that count: everything except warm-ups.
    var workSets: [PerformedSet] { sets.filter { $0.type.countsAsWork } }
    var topSet: PerformedSet? { StrengthMath.topSet(of: sets) }
    var usesWeight: Bool { workSets.contains { $0.weight > 0 } }
}

enum StrengthMath {
    /// Heaviest set (ties broken by reps), ignoring warm-ups.
    static func topSet(of sets: [PerformedSet]) -> PerformedSet? {
        sets.filter { $0.type.countsAsWork }.max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }
    }

    /// Percentage change, or nil when there is no meaningful baseline.
    static func percentChange(from old: Double?, to new: Double?) -> Double? {
        guard let old, let new, old > 0 else { return nil }
        return (new - old) / old * 100
    }

    static func roundToStep(_ value: Double, step: Double) -> Double {
        guard step > 0 else { return value }
        return (value / step).rounded() * step
    }
}

// MARK: - History index

/// Exercise history derived from logged workouts, rebuilt on demand so it always reflects edits.
struct HistoryIndex {
    private(set) var byExercise: [UUID: [ExercisePerformance]] = [:]

    init(performances: [ExercisePerformance]) {
        for p in performances {
            guard let id = p.exerciseID else { continue }
            byExercise[id, default: []].append(p)
        }
        for key in byExercise.keys {
            byExercise[key]?.sort { $0.date < $1.date }
        }
    }

    init(sessions: [WorkoutSession], excluding excludedSession: UUID? = nil) {
        self.init(performances: sessions
            .filter { $0.isCompleted && $0.id != excludedSession }
            .flatMap { HistoryIndex.performances(in: $0) })
    }

    /// Chronological history (oldest first).
    func history(for exerciseID: UUID) -> [ExercisePerformance] {
        byExercise[exerciseID] ?? []
    }

    func last(for exerciseID: UUID, before date: Date = .distantFuture) -> ExercisePerformance? {
        history(for: exerciseID).last { $0.date < date }
    }

    static func performances(in session: WorkoutSession) -> [ExercisePerformance] {
        session.orderedExercises.compactMap { we in
            let done = we.orderedSets.filter(\.isCompleted).map(PerformedSet.init)
            guard !we.isSkipped, !done.isEmpty else { return nil }
            return ExercisePerformance(
                sessionID: session.id,
                exerciseID: we.exercise?.id,
                exerciseName: we.exercise?.name ?? we.exerciseName,
                dayName: session.routine?.name ?? session.name,
                date: session.startedAt,
                sets: done)
        }
    }
}
