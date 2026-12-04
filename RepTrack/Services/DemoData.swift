#if DEBUG
import Foundation
import SwiftData

/// Sample history for screenshots in the simulator. Only used when the app is launched with
/// `-demo YES`, and always into a throwaway in-memory store, never your real data.
enum DemoData {
    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: "demo") }

    @MainActor
    static func populate(_ context: ModelContext, now: Date = .now) {
        ExerciseLibrary.seedIfNeeded(context)
        let cal = Calendar.current
        let start: [String: Double] = [
            "Barbell Bench Press": 125, "Incline Dumbbell Press": 40, "Cable Fly": 25, "Pec Deck Fly": 80,
            "Lat Pulldown": 100, "Seated Cable Row": 90, "Single-Arm Dumbbell Row": 45, "Barbell Row": 95,
            "Squat": 185, "Leg Press": 270, "Leg Curl": 70, "Leg Extension": 80, "Calf Raise": 120,
            "Shoulder Press": 70, "Lateral Raise": 15, "Front Raise": 15, "Reverse Fly": 12,
            "Dumbbell Curl": 25, "Hammer Curl": 25, "Rope Pushdown": 40, "Overhead Triceps Extension": 35,
        ]
        let today = cal.startOfDay(for: now)
        for daysAgo in stride(from: 42, through: 0, by: -1) {
            guard let day = cal.date(byAdding: .day, value: -daysAgo, to: today) else { continue }
            let weekday = cal.component(.weekday, from: day)
            _ = weekday
            guard let r = WorkoutStore.scheduledRoutine(on: day, schedule: (try? context.fetch(FetchDescriptor<ScheduleEntry>())) ?? []) else { continue }
            let when = day.addingTimeInterval(18 * 3600)
            let s = WorkoutStore.ensureTodaySession(routine: r, context: context, now: when)
            let week = Double(6 - daysAgo / 7)
            for (i, we) in s.orderedExercises.enumerated() {
                guard let name = we.exercise?.name, let base = start[name] else { continue }
                // Mostly going up, with the odd flat or lighter week.
                let bump = (name.count + Int(week)) % 5 == 0 ? max(0, week - 1) : week
                let weight = base + bump * (base >= 100 ? 5 : 2.5)
                let setCount = daysAgo == 0 ? [3, 2, 1, 0][min(i, 3)] : 3
                for j in 0..<setCount {
                    WorkoutStore.addSet(to: we, weight: weight, reps: [10, 9, 8][j], context: context)
                }
            }
        }
        WorkoutStore.save(context)
    }
}
#endif
