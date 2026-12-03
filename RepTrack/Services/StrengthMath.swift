import Foundation

/// A single logged set, as a plain value (decoupled from SwiftData for testing and analytics).
struct PerformedSet: Hashable {
    var type: SetType
    var weight: Double
    var reps: Int
    var durationSeconds: Int = 0
    var rpe: Double? = nil

    init(type: SetType = .working, weight: Double, reps: Int, durationSeconds: Int = 0, rpe: Double? = nil) {
        self.type = type
        self.weight = weight
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.rpe = rpe
    }

    init(_ log: SetLog) {
        self.init(type: log.type, weight: log.weight, reps: log.reps, durationSeconds: log.durationSeconds, rpe: log.rpe)
    }
}

/// Everything that happened to one exercise in one completed workout.
struct ExercisePerformance: Identifiable, Hashable {
    var id: UUID = UUID()
    var sessionID: UUID
    var exerciseID: UUID?
    var exerciseName: String
    var date: Date
    var kind: ExerciseKind
    var repMin: Int
    var repMax: Int
    var effort: EffortFeedback?
    /// Completed sets only, in logged order (including warm-ups).
    var sets: [PerformedSet]

    /// Sets that count as work: completed working and drop sets.
    var workSets: [PerformedSet] { sets.filter { $0.type.countsAsWork } }
    /// Straight working sets only — what progression decisions are based on.
    var workingSets: [PerformedSet] { sets.filter { $0.type == .working } }

    var volume: Double { StrengthMath.volume(of: sets, kind: kind) }
    var estimatedOneRepMax: Double? { StrengthMath.bestOneRepMax(of: sets, kind: kind) }
    var topSet: PerformedSet? { StrengthMath.topSet(of: sets, kind: kind) }
    var totalReps: Int { workSets.reduce(0) { $0 + $1.reps } }
    var longestHold: Int { workSets.map(\.durationSeconds).max() ?? 0 }
}

/// Metric definitions. Every number shown in the app is computed here.
enum StrengthMath {
    /// Epley is unreliable for high-rep sets, so estimates are only made up to this many reps.
    static let maxRepsForEstimate = 12

    /// Epley formula: 1RM ≈ w × (1 + reps / 30). A 1-rep set is its own 1RM.
    /// Returns nil when the estimate would be meaningless.
    static func estimatedOneRepMax(weight: Double, reps: Int) -> Double? {
        guard weight > 0, reps > 0, reps <= maxRepsForEstimate else { return nil }
        if reps == 1 { return weight }
        return weight * (1 + Double(reps) / 30)
    }

    /// Volume = Σ weight × reps over completed working and drop sets.
    /// Only defined for weighted exercises: bodyweight, assisted and timed sets have no
    /// comparable external load, so they are excluded rather than misreported.
    static func volume(of sets: [PerformedSet], kind: ExerciseKind) -> Double {
        guard kind.supportsVolumeAndOneRepMax else { return 0 }
        return sets.filter { $0.type.countsAsWork }.reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    static func bestOneRepMax(of sets: [PerformedSet], kind: ExerciseKind) -> Double? {
        guard kind.supportsVolumeAndOneRepMax else { return nil }
        return sets.filter { $0.type.countsAsWork }
            .compactMap { estimatedOneRepMax(weight: $0.weight, reps: $0.reps) }
            .max()
    }

    /// The "best" set of a workout, by the rule that makes sense for each kind:
    /// heaviest (then most reps); for assisted, least assistance; for timed, longest hold.
    static func topSet(of sets: [PerformedSet], kind: ExerciseKind) -> PerformedSet? {
        let work = sets.filter { $0.type.countsAsWork }
        switch kind {
        case .weighted, .bodyweight:
            return work.max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }
        case .assisted:
            return work.min { ($0.weight, -$0.reps) < ($1.weight, -$1.reps) }
        case .duration:
            return work.max { ($0.durationSeconds, $0.weight) < ($1.durationSeconds, $1.weight) }
        }
    }

    /// Percentage change, or nil when there is no meaningful baseline (avoids "+∞%").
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

/// Exercise history derived from completed workouts, rebuilt on demand so analytics and
/// PRs always reflect edits to past workouts.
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
        let perfs = sessions
            .filter { $0.isCompleted && $0.id != excludedSession }
            .flatMap { HistoryIndex.performances(in: $0) }
        self.init(performances: perfs)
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
                date: session.startedAt,
                kind: we.kind,
                repMin: we.repMin,
                repMax: we.repMax,
                effort: we.effort,
                sets: done)
        }
    }
}
