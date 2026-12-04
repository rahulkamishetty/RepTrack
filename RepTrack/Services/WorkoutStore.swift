import Foundation
import SwiftData

/// One exercise on the Today screen: either from today's logged workout or, before anything is
/// logged, from the day's plan.
struct TodayItem: Identifiable {
    var id: UUID { exercise.id }
    let exercise: Exercise
    let workoutExercise: WorkoutExercise?
    let plannedSets: Int

    var sets: [SetLog] { workoutExercise?.orderedSets.filter(\.isCompleted) ?? [] }
}

/// All reads and writes for the simple workout flow. Every write saves immediately.
@MainActor
enum WorkoutStore {
    // MARK: - Reading

    static func session(on date: Date, in sessions: [WorkoutSession]) -> WorkoutSession? {
        sessions.filter { Calendar.current.isDate($0.startedAt, inSameDayAs: date) }
            .max { $0.startedAt < $1.startedAt }
    }

    static func scheduledRoutine(on date: Date, schedule: [ScheduleEntry]) -> Routine? {
        let weekday = Calendar.current.component(.weekday, from: date)
        return schedule.first { $0.weekday == weekday }?.routine
    }

    /// What today is: the logged workout's day if there is one, otherwise the scheduled day.
    static func todayRoutine(session: WorkoutSession?, schedule: [ScheduleEntry], now: Date = .now) -> Routine? {
        session?.routine ?? scheduledRoutine(on: now, schedule: schedule)
    }

    static func items(session: WorkoutSession?, routine: Routine?, history: HistoryIndex, now: Date = .now) -> [TodayItem] {
        if let session, !session.orderedExercises.isEmpty {
            return session.orderedExercises.compactMap { we in
                guard let ex = we.exercise, !we.isSkipped else { return nil }
                return TodayItem(exercise: ex, workoutExercise: we,
                                 plannedSets: plannedSets(ex, routine: routine, history: history, now: now))
            }
        }
        return (routine?.orderedExercises ?? []).compactMap { re in
            guard let ex = re.exercise else { return nil }
            return TodayItem(exercise: ex, workoutExercise: nil,
                             plannedSets: plannedSets(ex, routine: routine, history: history, now: now))
        }
    }

    static func plannedSets(_ exercise: Exercise, routine: Routine?, history: HistoryIndex, now: Date = .now) -> Int {
        if let re = routine?.orderedExercises.first(where: { $0.exercise?.id == exercise.id }) { return re.targetSets }
        let last = history.last(for: exercise.id, before: Calendar.current.startOfDay(for: now))
        return max(3, last?.workSets.count ?? 0)
    }

    /// The most recent time this exercise was done before today.
    static func lastTime(_ exercise: Exercise, history: HistoryIndex, now: Date = .now) -> ExercisePerformance? {
        history.last(for: exercise.id, before: Calendar.current.startOfDay(for: now))
    }

    static func allSessions(_ context: ModelContext) -> [WorkoutSession] {
        (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
    }

    // MARK: - Today's workout

    /// Returns today's workout, creating it from the day's plan on first use.
    @discardableResult
    static func ensureTodaySession(routine: Routine?, context: ModelContext, now: Date = .now) -> WorkoutSession {
        if let existing = session(on: now, in: allSessions(context)) { return existing }
        let s = WorkoutSession(name: routine?.name ?? "Workout", routine: routine, startedAt: now)
        s.status = .completed
        context.insert(s)
        for re in routine?.orderedExercises ?? [] {
            guard let ex = re.exercise else { continue }
            append(ex, to: s, restSeconds: re.restSeconds, context: context)
        }
        save(context)
        return s
    }

    /// The row for this exercise in today's workout (created if needed).
    static func workoutExercise(for exercise: Exercise, routine: Routine?, context: ModelContext, now: Date = .now) -> WorkoutExercise {
        let s = ensureTodaySession(routine: routine, context: context, now: now)
        if let we = s.orderedExercises.first(where: { $0.exercise?.id == exercise.id }) {
            we.isSkipped = false
            return we
        }
        let we = append(exercise, to: s, restSeconds: defaultRest, context: context)
        save(context)
        return we
    }

    @discardableResult
    static func addSet(to we: WorkoutExercise, weight: Double, reps: Int, context: ModelContext) -> SetLog {
        let s = SetLog(order: (we.orderedSets.map(\.order).max() ?? -1) + 1, type: .working, weight: weight, reps: reps)
        s.isCompleted = true
        s.completedAt = .now
        context.insert(s)
        s.workoutExercise = we
        if we.sets?.contains(where: { $0.id == s.id }) != true { we.sets = (we.sets ?? []) + [s] }
        we.session?.endedAt = .now
        save(context)
        return s
    }

    static func update(_ set: SetLog, weight: Double, reps: Int, context: ModelContext) {
        set.weight = weight
        set.reps = reps
        save(context)
    }

    static func delete(_ set: SetLog, context: ModelContext) {
        let we = set.workoutExercise
        we?.sets?.removeAll { $0.id == set.id }
        context.delete(set)
        for (i, s) in (we?.orderedSets ?? []).enumerated() { s.order = i }
        save(context)
    }

    // MARK: - Editing today

    /// Switches today to another day (e.g. Back instead of Chest). Exercises that already have
    /// sets logged are kept; the rest are replaced by the new day's plan.
    static func switchDay(_ session: WorkoutSession, to routine: Routine, context: ModelContext) {
        session.routine = routine
        session.name = routine.name
        let kept = session.orderedExercises.filter { !$0.orderedSets.filter(\.isCompleted).isEmpty }
        for we in session.orderedExercises where !kept.contains(where: { $0.id == we.id }) {
            session.exercises?.removeAll { $0.id == we.id }
            context.delete(we)
        }
        for re in routine.orderedExercises {
            guard let ex = re.exercise, !kept.contains(where: { $0.exercise?.id == ex.id }) else { continue }
            append(ex, to: session, restSeconds: re.restSeconds, context: context)
        }
        // Planned exercises first in the day's order, then anything extra that was logged.
        let planIDs = routine.orderedExercises.compactMap { $0.exercise?.id }
        let ordered = session.orderedExercises.sorted { a, b in
            let ia = planIDs.firstIndex(of: a.exercise?.id ?? UUID()) ?? Int.max
            let ib = planIDs.firstIndex(of: b.exercise?.id ?? UUID()) ?? Int.max
            return ia == ib ? a.order < b.order : ia < ib
        }
        for (i, we) in ordered.enumerated() { we.order = i }
        save(context)
    }

    static func addExercise(_ exercise: Exercise, to session: WorkoutSession, context: ModelContext) {
        if let we = session.orderedExercises.first(where: { $0.exercise?.id == exercise.id }) {
            we.isSkipped = false
        } else {
            append(exercise, to: session, restSeconds: defaultRest, context: context)
        }
        save(context)
    }

    static func removeExercise(_ we: WorkoutExercise, context: ModelContext) {
        let session = we.session
        session?.exercises?.removeAll { $0.id == we.id }
        context.delete(we)
        for (i, e) in (session?.orderedExercises ?? []).enumerated() { e.order = i }
        save(context)
    }

    static func moveExercises(in session: WorkoutSession, from source: IndexSet, to destination: Int, context: ModelContext) {
        var list = session.orderedExercises
        list.move(fromOffsets: source, toOffset: destination)
        for (i, e) in list.enumerated() { e.order = i }
        save(context)
    }

    /// "Save for every Thursday": copies today's exercise list into the day's plan and puts
    /// that day on this weekday in the schedule.
    static func saveAsUsual(_ session: WorkoutSession, context: ModelContext) {
        let routine: Routine
        if let r = session.routine {
            routine = r
        } else {
            let count = (try? context.fetchCount(FetchDescriptor<Routine>())) ?? 0
            routine = Routine(name: session.name, sortOrder: count)
            context.insert(routine)
            session.routine = routine
        }
        let existing = routine.orderedExercises
        var keep: [UUID] = []
        for (i, we) in session.orderedExercises.enumerated() {
            guard let ex = we.exercise else { continue }
            if let re = existing.first(where: { $0.exercise?.id == ex.id }) {
                re.order = i
                re.restSeconds = we.restSeconds
                keep.append(re.id)
            } else {
                let re = RoutineExercise(exercise: ex, order: i, targetSets: max(3, we.orderedSets.count), restSeconds: we.restSeconds)
                context.insert(re)
                re.routine = routine
                if routine.exercises?.contains(where: { $0.id == re.id }) != true { routine.exercises = (routine.exercises ?? []) + [re] }
                keep.append(re.id)
            }
        }
        for re in existing where !keep.contains(re.id) {
            routine.exercises?.removeAll { $0.id == re.id }
            context.delete(re)
        }
        setSchedule(weekday: Calendar.current.component(.weekday, from: session.startedAt), to: routine, context: context)
        save(context)
    }

    // MARK: - Plan (days & schedule)

    static func setSchedule(weekday: Int, to routine: Routine?, context: ModelContext) {
        let entries = (try? context.fetch(FetchDescriptor<ScheduleEntry>())) ?? []
        let entry = entries.first { $0.weekday == weekday } ?? {
            let e = ScheduleEntry(weekday: weekday)
            context.insert(e)
            return e
        }()
        entry.routine = routine
        save(context)
    }

    @discardableResult
    static func createRoutine(named name: String, context: ModelContext) -> Routine {
        let count = (try? context.fetchCount(FetchDescriptor<Routine>())) ?? 0
        let r = Routine(name: name, sortOrder: count)
        context.insert(r)
        save(context)
        return r
    }

    static func addExercise(_ exercise: Exercise, to routine: Routine, context: ModelContext) {
        guard !routine.orderedExercises.contains(where: { $0.exercise?.id == exercise.id }) else { return }
        let re = RoutineExercise(exercise: exercise, order: (routine.orderedExercises.map(\.order).max() ?? -1) + 1,
                                 restSeconds: defaultRest)
        context.insert(re)
        re.routine = routine
        if routine.exercises?.contains(where: { $0.id == re.id }) != true { routine.exercises = (routine.exercises ?? []) + [re] }
        save(context)
    }

    static func removeExercise(_ re: RoutineExercise, context: ModelContext) {
        let routine = re.routine
        routine?.exercises?.removeAll { $0.id == re.id }
        context.delete(re)
        for (i, e) in (routine?.orderedExercises ?? []).enumerated() { e.order = i }
        save(context)
    }

    static func moveExercises(in routine: Routine, from source: IndexSet, to destination: Int, context: ModelContext) {
        var list = routine.orderedExercises
        list.move(fromOffsets: source, toOffset: destination)
        for (i, e) in list.enumerated() { e.order = i }
        save(context)
    }

    static func deleteRoutine(_ routine: Routine, context: ModelContext) {
        context.delete(routine)
        save(context)
    }

    /// Finds an exercise by name (case-insensitive) or creates a custom one.
    /// A deleted exercise with that name comes back, with its history.
    static func exercise(named name: String, context: ModelContext, guess muscle: MuscleGroup = .chest) -> Exercise {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = existingExercise(named: trimmed, context: context) {
            match.isArchived = false
            save(context)
            return match
        }
        let ex = Exercise(name: trimmed, primary: muscle, equipment: .other, isCustom: true)
        context.insert(ex)
        save(context)
        return ex
    }

    /// Any exercise with this name (case-insensitive), deleted ones included.
    static func existingExercise(named name: String, excluding: Exercise? = nil, context: ModelContext) -> Exercise? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let matches = all.filter { $0.id != excluding?.id && $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }
        return matches.first { !$0.isArchived } ?? matches.first
    }

    // MARK: - Exercise list

    /// Saves a new exercise or changes to an existing one. Returns nil if another exercise already has the name.
    @discardableResult
    static func saveExercise(_ existing: Exercise?, name: String, primary: MuscleGroup, equipment: Equipment,
                             kind: ExerciseKind, context: ModelContext) -> Exercise? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var target = existing
        if let clash = existingExercise(named: trimmed, excluding: existing, context: context) {
            // Re-adding a deleted exercise brings it back instead of making a duplicate.
            guard existing == nil, clash.isArchived else { return nil }
            clash.isArchived = false
            target = clash
        }
        let ex = target ?? {
            let e = Exercise(name: trimmed, primary: primary, equipment: equipment, kind: kind, isCustom: true)
            context.insert(e)
            return e
        }()
        ex.name = trimmed
        ex.primaryMuscleRaw = primary.rawValue
        ex.secondaryMusclesRaw.removeAll { $0 == primary.rawValue }
        ex.equipmentRaw = equipment.rawValue
        ex.kindRaw = kind.rawValue
        save(context)
        return ex
    }

    /// Removes an exercise from the list and from every day's plan. Workouts already logged keep it.
    static func deleteExercise(_ exercise: Exercise, context: ModelContext) {
        for re in exercise.routineEntries ?? [] { removeExercise(re, context: context) }
        exercise.isArchived = true
        save(context)
    }

    // MARK: - Day muscles

    static func setMuscles(_ muscles: [MuscleGroup], for routine: Routine, context: ModelContext) {
        routine.targetMuscles = muscles
        save(context)
    }

    // MARK: - Housekeeping

    /// Workouts from the previous version of the app could be left "in progress" with
    /// unticked sets. Keep what was actually lifted and close them.
    static func cleanUpLegacy(_ context: ModelContext) {
        for s in allSessions(context) where s.status == .active {
            for we in s.orderedExercises {
                for set in we.orderedSets where !set.isCompleted {
                    we.sets?.removeAll { $0.id == set.id }
                    context.delete(set)
                }
            }
            s.pausedAt = nil
            s.status = .completed
            s.endedAt = s.endedAt ?? s.startedAt
        }
        save(context)
    }

    // MARK: - Internals

    static var defaultRest: Int {
        let v = UserDefaults.standard.integer(forKey: SettingsKey.defaultRest)
        return v > 0 ? v : 90
    }

    @discardableResult
    private static func append(_ exercise: Exercise, to session: WorkoutSession, restSeconds: Int, context: ModelContext) -> WorkoutExercise {
        let we = WorkoutExercise(exercise: exercise, order: (session.orderedExercises.map(\.order).max() ?? -1) + 1,
                                 restSeconds: restSeconds)
        context.insert(we)
        we.session = session
        if session.exercises?.contains(where: { $0.id == we.id }) != true { session.exercises = (session.exercises ?? []) + [we] }
        return we
    }

    static func save(_ context: ModelContext) {
        try? context.save()
    }
}
