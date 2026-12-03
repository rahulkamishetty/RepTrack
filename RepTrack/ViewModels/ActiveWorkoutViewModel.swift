import Foundation
import SwiftData
import Observation

struct PRCelebration: Identifiable, Equatable {
    let id = UUID()
    let exerciseName: String
    let kinds: [PRKind]
    let previous: String
    let new: String
}

/// Drives the live workout screen. Every mutation is saved immediately so a call, crash or
/// restart never loses logged sets.
@MainActor
@Observable
final class ActiveWorkoutViewModel {
    let session: WorkoutSession
    @ObservationIgnored let context: ModelContext
    @ObservationIgnored let timer: RestTimer

    private(set) var history: HistoryIndex
    var celebration: PRCelebration?
    /// PR kinds already celebrated per workout-exercise, so the same record isn't announced twice.
    @ObservationIgnored private var celebrated: [UUID: Set<PRKind>] = [:]

    var unit: WeightUnit { AppSettings.unit }

    init(session: WorkoutSession, context: ModelContext, timer: RestTimer) {
        self.session = session
        self.context = context
        self.timer = timer
        let all = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        self.history = HistoryIndex(sessions: all, excluding: session.id)
    }

    // MARK: - Creating workouts

    /// Starts a workout from a routine, prefilling each exercise from its most recent performance.
    @discardableResult
    static func startWorkout(from routine: Routine?, name: String? = nil, context: ModelContext) -> WorkoutSession {
        let session = WorkoutSession(name: name ?? routine?.name ?? "Workout", routine: routine)
        context.insert(session)
        let all = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        let history = HistoryIndex(sessions: all, excluding: session.id)
        for (i, item) in (routine?.orderedExercises ?? []).enumerated() {
            guard let ex = item.exercise else { continue }
            let we = WorkoutExercise(exercise: ex, order: i, repMin: item.repMin, repMax: item.repMax, restSeconds: item.restSeconds)
            if !item.notes.isEmpty { we.notes = item.notes }
            context.insert(we)
            we.session = session
            prefill(we, last: history.last(for: ex.id), targetSets: item.targetSets,
                    targetWeight: item.targetWeight, targetDuration: item.targetDurationSeconds, context: context)
        }
        try? context.save()
        return session
    }

    /// "Repeat last week's workout": copies a past session's exercises and sets as editable targets.
    @discardableResult
    static func repeatWorkout(_ source: WorkoutSession, context: ModelContext) -> WorkoutSession {
        let session = WorkoutSession(name: source.name, routine: source.routine)
        context.insert(session)
        for (i, old) in source.orderedExercises.enumerated() where !old.isSkipped {
            guard let ex = old.exercise else { continue }
            let we = WorkoutExercise(exercise: ex, order: i, repMin: old.repMin, repMax: old.repMax, restSeconds: old.restSeconds)
            context.insert(we)
            we.session = session
            for (j, s) in old.orderedSets.filter(\.isCompleted).enumerated() {
                let copy = SetLog(order: j, type: s.type, weight: s.weight, reps: s.reps, durationSeconds: s.durationSeconds)
                context.insert(copy)
                copy.workoutExercise = we
            }
        }
        try? context.save()
        return session
    }

    static func prefill(_ we: WorkoutExercise, last: ExercisePerformance?, targetSets: Int,
                        targetWeight: Double, targetDuration: Int, context: ModelContext) {
        var templates: [PerformedSet] = last?.sets ?? []
        let workingCount = templates.filter { $0.type == .working }.count
        if workingCount < targetSets {
            let base = templates.last { $0.type == .working }
                ?? PerformedSet(type: .working, weight: targetWeight, reps: we.repMin, durationSeconds: targetDuration)
            templates += Array(repeating: base, count: targetSets - workingCount)
        }
        for (i, t) in templates.enumerated() {
            let s = SetLog(order: i, type: t.type, weight: t.weight, reps: t.reps, durationSeconds: t.durationSeconds)
            context.insert(s)
            s.workoutExercise = we
        }
    }

    // MARK: - Lookups for the UI

    func previous(for we: WorkoutExercise) -> ExercisePerformance? {
        guard let id = we.exercise?.id else { return nil }
        return history.last(for: id)
    }

    /// Previous performance aligned by set position within the same set type.
    func previousSet(for set: SetLog, in we: WorkoutExercise) -> PerformedSet? {
        guard let prev = previous(for: we) else { return nil }
        let sameType = we.orderedSets.filter { $0.type == set.type }
        guard let index = sameType.firstIndex(where: { $0.id == set.id }) else { return nil }
        let prevSameType = prev.sets.filter { $0.type == set.type }
        return prevSameType.indices.contains(index) ? prevSameType[index] : nil
    }

    func recommendation(for we: WorkoutExercise) -> Recommendation? {
        guard let ex = we.exercise else { return nil }
        return ProgressionEngine.recommend(.init(
            kind: ex.kind, repMin: we.repMin, repMax: we.repMax,
            increment: AppSettings.increment(for: ex), unit: unit,
            history: history.history(for: ex.id)))
    }

    func bests(for we: WorkoutExercise) -> PersonalBests {
        guard let id = we.exercise?.id else { return PersonalBests() }
        return PRDetector.bests(for: history.history(for: id))
    }

    /// PR kinds this completed set beats (for the inline trophy indicator).
    func records(for set: SetLog, in we: WorkoutExercise) -> [PRKind] {
        guard set.isCompleted else { return [] }
        let done = we.orderedSets.filter { $0.isCompleted && $0.order <= set.order }.map(PerformedSet.init)
        let vol = StrengthMath.volume(of: done, kind: we.kind)
        return PRDetector.liveRecords(for: PerformedSet(set), kind: we.kind, bests: bests(for: we), sessionVolume: vol)
            .filter { $0 != .volume }
    }

    var completedSetCount: Int {
        session.orderedExercises.reduce(0) { $0 + $1.orderedSets.filter(\.isCompleted).count }
    }

    var totalSetCount: Int {
        session.orderedExercises.filter { !$0.isSkipped }.reduce(0) { $0 + $1.orderedSets.count }
    }

    var currentVolume: Double {
        session.orderedExercises.reduce(0) { total, we in
            total + StrengthMath.volume(of: we.orderedSets.filter(\.isCompleted).map(PerformedSet.init), kind: we.kind)
        }
    }

    // MARK: - Set mutations

    func toggleComplete(_ set: SetLog, in we: WorkoutExercise) {
        set.isCompleted.toggle()
        set.completedAt = set.isCompleted ? .now : nil
        save()
        guard set.isCompleted else { return }
        Haptics.setCompleted()

        // Drop sets are done back-to-back, so no rest before one.
        if UserDefaults.standard.object(forKey: SettingsKey.autoStartRest) as? Bool ?? true,
           nextSet(after: set, in: we)?.type != .drop {
            timer.start(seconds: we.restSeconds, exerciseName: we.exercise?.name ?? we.exerciseName)
        }
        checkRecords(set, in: we)
    }

    private func nextSet(after set: SetLog, in we: WorkoutExercise) -> SetLog? {
        we.orderedSets.first { $0.order > set.order }
    }

    private func checkRecords(_ set: SetLog, in we: WorkoutExercise) {
        let done = we.orderedSets.filter(\.isCompleted).map(PerformedSet.init)
        let vol = StrengthMath.volume(of: done, kind: we.kind)
        let bests = bests(for: we)
        let kinds = PRDetector.liveRecords(for: PerformedSet(set), kind: we.kind, bests: bests, sessionVolume: vol)
        let fresh = kinds.filter { !(celebrated[we.id]?.contains($0) ?? false) }
        guard let headline = fresh.first else { return }
        celebrated[we.id, default: []].formUnion(fresh)

        let u = unit.symbol
        let (prev, new): (String, String) = switch headline {
        case .heaviestWeight: ("\(Fmt.number(bests.heaviest ?? 0)) \(u)", "\(Fmt.number(set.weight)) \(u)")
        case .estimatedOneRepMax:
            ("\(Fmt.number(bests.oneRepMax ?? 0)) \(u)",
             "\(Fmt.number(StrengthMath.estimatedOneRepMax(weight: set.weight, reps: set.reps) ?? 0)) \(u)")
        case .repsAtWeight:
            ("\(bests.repsAtWeight[PersonalBests.key(set.weight)] ?? 0) reps", "\(set.reps) reps @ \(Fmt.number(set.weight)) \(u)")
        case .volume: (Fmt.volume(bests.volume ?? 0, unit), Fmt.volume(vol, unit))
        case .mostReps: ("\(bests.mostReps ?? 0) reps", "\(set.reps) reps")
        case .longestHold: (Fmt.seconds(bests.longestHold ?? 0), Fmt.seconds(set.durationSeconds))
        case .leastAssistance: ("\(Fmt.number(bests.leastAssistance ?? 0)) \(u)", "\(Fmt.number(set.weight)) \(u)")
        }
        celebration = PRCelebration(exerciseName: we.exercise?.name ?? we.exerciseName, kinds: fresh, previous: prev, new: new)
        Haptics.success()
    }

    func adjustWeight(_ set: SetLog, in we: WorkoutExercise, by direction: Double) {
        let step = AppSettings.increment(for: we.exercise)
        set.weight = max(0, StrengthMath.roundToStep(set.weight + direction * step, step: 0.25))
        Haptics.tap()
        save()
    }

    func adjustReps(_ set: SetLog, by delta: Int) {
        set.reps = max(0, set.reps + delta)
        Haptics.tap()
        save()
    }

    func adjustDuration(_ set: SetLog, by delta: Int) {
        set.durationSeconds = max(0, set.durationSeconds + delta)
        Haptics.tap()
        save()
    }

    func addSet(to we: WorkoutExercise, type: SetType = .working) {
        let template = we.orderedSets.last { $0.type == type } ?? we.orderedSets.last
        let s = SetLog(order: (we.orderedSets.map(\.order).max() ?? -1) + 1, type: type,
                       weight: template?.weight ?? 0, reps: template?.reps ?? we.repMin,
                       durationSeconds: template?.durationSeconds ?? 30)
        if type == .drop, let w = template?.weight {
            s.weight = StrengthMath.roundToStep(w * 0.8, step: 0.5)
        }
        context.insert(s)
        s.workoutExercise = we
        save()
    }

    func removeSet(_ set: SetLog, from we: WorkoutExercise) {
        we.sets?.removeAll { $0.id == set.id }
        context.delete(set)
        renumberSets(we)
        save()
    }

    func setType(_ set: SetLog, to type: SetType, in we: WorkoutExercise) {
        set.type = type
        // Keep warm-ups first so they never interleave with working sets.
        if type == .warmup {
            let others = we.orderedSets.filter { $0.id != set.id }
            let warmups = others.filter { $0.type == .warmup }
            let rest = others.filter { $0.type != .warmup }
            for (i, s) in (warmups + [set] + rest).enumerated() { s.order = i }
        }
        save()
    }

    func applyRecommendation(_ rec: Recommendation, to we: WorkoutExercise) {
        for s in we.orderedSets where s.type == .working && !s.isCompleted {
            if let w = rec.weight { s.weight = w }
            if let d = rec.durationSeconds { s.durationSeconds = d } else { s.reps = rec.repMin }
        }
        Haptics.tap()
        save()
    }

    private func renumberSets(_ we: WorkoutExercise) {
        for (i, s) in we.orderedSets.enumerated() { s.order = i }
    }

    // MARK: - Exercise mutations

    func addExercise(_ exercise: Exercise) {
        let order = (session.orderedExercises.map(\.order).max() ?? -1) + 1
        let we = WorkoutExercise(exercise: exercise, order: order,
                                 restSeconds: UserDefaults.standard.integer(forKey: SettingsKey.defaultRest).nonZero ?? 90)
        if exercise.kind == .duration { we.repMin = 30; we.repMax = 60 }
        context.insert(we)
        we.session = session
        Self.prefill(we, last: history.last(for: exercise.id), targetSets: 3, targetWeight: 0, targetDuration: 30, context: context)
        save()
    }

    func replaceExercise(_ we: WorkoutExercise, with exercise: Exercise) {
        for s in we.orderedSets { context.delete(s) }
        we.sets = []
        we.exercise = exercise
        we.exerciseName = exercise.name
        we.isSkipped = false
        we.effort = nil
        Self.prefill(we, last: history.last(for: exercise.id), targetSets: 3, targetWeight: 0, targetDuration: 30, context: context)
        save()
    }

    func removeExercise(_ we: WorkoutExercise) {
        session.exercises?.removeAll { $0.id == we.id }
        context.delete(we)
        for (i, e) in session.orderedExercises.enumerated() { e.order = i }
        save()
    }

    func moveExercises(from source: IndexSet, to destination: Int) {
        var list = session.orderedExercises
        list.move(fromOffsets: source, toOffset: destination)
        for (i, e) in list.enumerated() { e.order = i }
        save()
    }

    func toggleSkip(_ we: WorkoutExercise) {
        we.isSkipped.toggle()
        save()
    }

    // MARK: - Session lifecycle

    func togglePause() {
        if let pausedAt = session.pausedAt {
            session.accumulatedPauseSeconds += Date.now.timeIntervalSince(pausedAt)
            session.pausedAt = nil
            if timer.isPaused { timer.resume() }
        } else {
            session.pausedAt = .now
            if timer.isActive && !timer.isPaused { timer.pause() }
        }
        save()
    }

    /// Completes the workout. Unfinished sets are dropped so history reflects what was lifted.
    func finish() {
        if session.isPaused { togglePause() }
        for we in session.orderedExercises {
            for s in we.orderedSets where !s.isCompleted { context.delete(s); we.sets?.removeAll { $0.id == s.id } }
            if we.orderedSets.isEmpty { we.isSkipped = true }
        }
        session.endedAt = .now
        session.status = .completed
        timer.skip()
        Haptics.success()
        save()
    }

    func discard() {
        timer.skip()
        context.delete(session)
        save()
    }

    /// PRs set in this workout (valid after `finish()`).
    func sessionRecords() -> [PersonalRecordEvent] {
        let all = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        let index = HistoryIndex(sessions: all)
        return session.orderedExercises.compactMap(\.exercise?.id).flatMap { id in
            PRDetector.events(for: index.history(for: id)).filter { $0.sessionID == session.id }
        }
    }

    func save() {
        try? context.save()
    }
}

extension Int {
    var nonZero: Int? { self == 0 ? nil : self }
}
