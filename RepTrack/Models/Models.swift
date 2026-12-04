import Foundation
import SwiftData

// All models give every stored property a default value and keep relationships optional,
// so the store can be mirrored to CloudKit (iCloud) without a migration.

// MARK: - Exercise

@Model
final class Exercise {
    var id: UUID = UUID()
    var name: String = ""
    var primaryMuscleRaw: String = MuscleGroup.chest.rawValue
    var secondaryMusclesRaw: [String] = []
    var equipmentRaw: String = Equipment.barbell.rawValue
    var kindRaw: String = ExerciseKind.weighted.rawValue
    var instructions: String = ""
    var isCustom: Bool = false
    /// Hidden from lists after the user deletes it. Kept so past workouts still show it.
    var isArchived: Bool = false
    /// The built-in library name this exercise was seeded from, so renaming it doesn't bring the original back.
    var libraryKey: String = ""
    /// Optional per-exercise progression step (in the user's unit). Overrides the equipment default.
    var incrementOverride: Double?
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \WorkoutExercise.exercise)
    var workoutEntries: [WorkoutExercise]? = []

    @Relationship(deleteRule: .nullify, inverse: \RoutineExercise.exercise)
    var routineEntries: [RoutineExercise]? = []

    init(name: String,
         primary: MuscleGroup,
         secondary: [MuscleGroup] = [],
         equipment: Equipment,
         kind: ExerciseKind = .weighted,
         instructions: String = "",
         isCustom: Bool = false) {
        self.name = name
        self.primaryMuscleRaw = primary.rawValue
        self.secondaryMusclesRaw = secondary.map(\.rawValue)
        self.equipmentRaw = equipment.rawValue
        self.kindRaw = kind.rawValue
        self.instructions = instructions
        self.isCustom = isCustom
    }

    var primaryMuscle: MuscleGroup {
        get { MuscleGroup(rawValue: primaryMuscleRaw) ?? .chest }
        set { primaryMuscleRaw = newValue.rawValue }
    }

    var secondaryMuscles: [MuscleGroup] {
        get { secondaryMusclesRaw.compactMap(MuscleGroup.init(rawValue:)) }
        set { secondaryMusclesRaw = newValue.map(\.rawValue) }
    }

    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .other }
        set { equipmentRaw = newValue.rawValue }
    }

    var kind: ExerciseKind {
        get { ExerciseKind(rawValue: kindRaw) ?? .weighted }
        set { kindRaw = newValue.rawValue }
    }
}

// MARK: - Routine (a planned workout template)

@Model
final class Routine {
    var id: UUID = UUID()
    var name: String = ""
    var splitName: String = "Custom"
    var notes: String = ""
    var sortOrder: Int = 0
    var createdAt: Date = Date()
    /// Muscles the user says this day trains, e.g. Push = chest, shoulders, triceps. Empty = not set yet.
    var targetMusclesRaw: [String] = []

    @Relationship(deleteRule: .cascade, inverse: \RoutineExercise.routine)
    var exercises: [RoutineExercise]? = []

    @Relationship(deleteRule: .nullify, inverse: \ScheduleEntry.routine)
    var scheduleEntries: [ScheduleEntry]? = []

    @Relationship(deleteRule: .nullify, inverse: \WorkoutSession.routine)
    var sessions: [WorkoutSession]? = []

    init(name: String, splitName: String = "Custom", sortOrder: Int = 0) {
        self.name = name
        self.splitName = splitName
        self.sortOrder = sortOrder
    }

    var orderedExercises: [RoutineExercise] {
        (exercises ?? []).sorted { $0.order < $1.order }
    }

    /// The muscles the user picked for this day, in body order.
    var targetMuscles: [MuscleGroup] {
        get { MuscleGroup.allCases.filter { targetMusclesRaw.contains($0.rawValue) } }
        set { targetMusclesRaw = MuscleGroup.allCases.filter(newValue.contains).map(\.rawValue) }
    }

    /// What this day trains: the user's own list if they set one, otherwise worked out from its exercises.
    var muscleGroups: [MuscleGroup] {
        if !targetMusclesRaw.isEmpty { return targetMuscles }
        let used = Set(orderedExercises.compactMap { $0.exercise?.primaryMuscle })
        return MuscleGroup.allCases.filter(used.contains)
    }
}

@Model
final class RoutineExercise {
    var id: UUID = UUID()
    var order: Int = 0
    var targetSets: Int = 3
    var repMin: Int = 8
    var repMax: Int = 12
    /// Target weight in the user's unit. 0 means "use last performance".
    var targetWeight: Double = 0
    var targetDurationSeconds: Int = 30
    var restSeconds: Int = 90
    var notes: String = ""

    var exercise: Exercise?
    var routine: Routine?

    init(exercise: Exercise, order: Int, targetSets: Int = 3, repMin: Int = 8, repMax: Int = 12,
         targetWeight: Double = 0, restSeconds: Int = 90) {
        self.exercise = exercise
        self.order = order
        self.targetSets = targetSets
        self.repMin = repMin
        self.repMax = repMax
        self.targetWeight = targetWeight
        self.restSeconds = restSeconds
    }
}

// MARK: - Weekly schedule

@Model
final class ScheduleEntry {
    /// Calendar weekday: 1 = Sunday … 7 = Saturday.
    var weekday: Int = 1
    /// nil means rest day.
    var routine: Routine?

    init(weekday: Int, routine: Routine? = nil) {
        self.weekday = weekday
        self.routine = routine
    }
}

// MARK: - Logged workout

@Model
final class WorkoutSession {
    var id: UUID = UUID()
    var name: String = "Workout"
    var startedAt: Date = Date()
    var endedAt: Date?
    var statusRaw: String = SessionStatus.active.rawValue
    var notes: String = ""
    /// When non-nil the workout is paused; the elapsed clock stops.
    var pausedAt: Date?
    var accumulatedPauseSeconds: Double = 0

    var routine: Routine?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.session)
    var exercises: [WorkoutExercise]? = []

    init(name: String, routine: Routine? = nil, startedAt: Date = .now) {
        self.name = name
        self.routine = routine
        self.startedAt = startedAt
    }

    var status: SessionStatus {
        get { SessionStatus(rawValue: statusRaw) ?? .active }
        set { statusRaw = newValue.rawValue }
    }

    var isCompleted: Bool { status == .completed }
    var isPaused: Bool { pausedAt != nil }

    var orderedExercises: [WorkoutExercise] {
        (exercises ?? []).sorted { $0.order < $1.order }
    }

    /// Active training time, excluding pauses.
    func duration(at now: Date = .now) -> TimeInterval {
        let end = endedAt ?? pausedAt ?? now
        return max(0, end.timeIntervalSince(startedAt) - accumulatedPauseSeconds)
    }

    var muscleGroups: [MuscleGroup] {
        var seen = Set<MuscleGroup>()
        return orderedExercises
            .filter { !$0.isSkipped && $0.completedWorkingSets.count > 0 }
            .compactMap { $0.exercise?.primaryMuscle }
            .filter { seen.insert($0).inserted }
    }
}

@Model
final class WorkoutExercise {
    var id: UUID = UUID()
    var order: Int = 0
    /// Snapshot so history survives deleting a custom exercise.
    var exerciseName: String = ""
    var notes: String = ""
    var isSkipped: Bool = false
    var restSeconds: Int = 90
    var repMin: Int = 8
    var repMax: Int = 12
    var effortRaw: String?

    var exercise: Exercise?
    var session: WorkoutSession?

    @Relationship(deleteRule: .cascade, inverse: \SetLog.workoutExercise)
    var sets: [SetLog]? = []

    init(exercise: Exercise, order: Int, repMin: Int = 8, repMax: Int = 12, restSeconds: Int = 90) {
        self.exercise = exercise
        self.exerciseName = exercise.name
        self.order = order
        self.repMin = repMin
        self.repMax = repMax
        self.restSeconds = restSeconds
    }

    var effort: EffortFeedback? {
        get { effortRaw.flatMap(EffortFeedback.init(rawValue:)) }
        set { effortRaw = newValue?.rawValue }
    }

    var kind: ExerciseKind { exercise?.kind ?? .weighted }

    var orderedSets: [SetLog] {
        (sets ?? []).sorted { $0.order < $1.order }
    }

    var completedWorkingSets: [SetLog] {
        orderedSets.filter { $0.isCompleted && $0.type.countsAsWork }
    }
}

@Model
final class SetLog {
    var id: UUID = UUID()
    var order: Int = 0
    var typeRaw: String = SetType.working.rawValue
    /// In the user's unit. Meaning depends on `ExerciseKind` (load, added load or assistance).
    var weight: Double = 0
    var reps: Int = 0
    var durationSeconds: Int = 0
    var rpe: Double?
    var isCompleted: Bool = false
    var completedAt: Date?

    var workoutExercise: WorkoutExercise?

    init(order: Int, type: SetType = .working, weight: Double = 0, reps: Int = 0, durationSeconds: Int = 0) {
        self.order = order
        self.typeRaw = type.rawValue
        self.weight = weight
        self.reps = reps
        self.durationSeconds = durationSeconds
    }

    var type: SetType {
        get { SetType(rawValue: typeRaw) ?? .working }
        set { typeRaw = newValue.rawValue }
    }

    /// Reps in reserve derived from RPE (RPE 10 = 0 RIR).
    var rir: Int? { rpe.map { max(0, Int((10 - $0).rounded())) } }
}

// MARK: - Body tracking

@Model
final class BodyMeasurement {
    var id: UUID = UUID()
    var date: Date = Date()
    var bodyWeight: Double?
    var bodyFatPercent: Double?
    var chest: Double?
    var arm: Double?
    var waist: Double?
    var leg: Double?
    var notes: String = ""

    init(date: Date = .now) {
        self.date = date
    }
}

@Model
final class ProgressPhoto {
    var id: UUID = UUID()
    var date: Date = Date()
    /// File name inside the app's protected photo directory (never in the shared photo library).
    var fileName: String = ""
    var caption: String = ""

    init(date: Date = .now, fileName: String, caption: String = "") {
        self.date = date
        self.fileName = fileName
        self.caption = caption
    }
}

// MARK: - Schema

enum RepTrackSchema {
    static let models: [any PersistentModel.Type] = [
        Exercise.self, Routine.self, RoutineExercise.self, ScheduleEntry.self,
        WorkoutSession.self, WorkoutExercise.self, SetLog.self,
        BodyMeasurement.self, ProgressPhoto.self,
    ]
}
