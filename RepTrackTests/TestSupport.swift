import Foundation
import SwiftData
@testable import RepTrack

@MainActor
enum TestSupport {
    static func container() throws -> ModelContainer {
        let schema = Schema(RepTrackSchema.models)
        return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
    }

    static func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 18) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    /// Builds a completed workout. Pass a context to persist it; both sides of every
    /// relationship are set so it also works for plain in-memory objects.
    @discardableResult
    static func session(_ context: ModelContext?, name: String = "Workout", date: Date,
                        _ items: [(Exercise, [PerformedSet])]) -> WorkoutSession {
        let s = WorkoutSession(name: name, startedAt: date)
        s.status = .completed
        s.endedAt = date.addingTimeInterval(3600)
        context?.insert(s)
        var wes: [WorkoutExercise] = []
        for (i, (ex, sets)) in items.enumerated() {
            let we = WorkoutExercise(exercise: ex, order: i)
            context?.insert(we)
            var logs: [SetLog] = []
            for (j, p) in sets.enumerated() {
                let log = SetLog(order: j, type: p.type, weight: p.weight, reps: p.reps, durationSeconds: p.durationSeconds)
                log.isCompleted = true
                log.rpe = p.rpe
                context?.insert(log)
                log.workoutExercise = we
                logs.append(log)
            }
            we.sets = logs
            we.session = s
            wes.append(we)
        }
        s.exercises = wes
        return s
    }

    static func bench() -> Exercise { Exercise(name: "Bench Press", primary: .chest, secondary: [.triceps], equipment: .barbell) }
    static func row() -> Exercise { Exercise(name: "Barbell Row", primary: .back, secondary: [.biceps], equipment: .barbell) }
}
