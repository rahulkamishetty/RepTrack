import Foundation
import SwiftData

/// Built-in exercise library, original descriptions, no network required.
enum ExerciseLibrary {
    struct Entry {
        let name: String
        let primary: MuscleGroup
        let secondary: [MuscleGroup]
        let equipment: Equipment
        let kind: ExerciseKind
        let instructions: String
    }

    static let entries: [Entry] = [
        // Chest
        .init(name: "Barbell Bench Press", primary: .chest, secondary: [.triceps, .shoulders], equipment: .barbell, kind: .weighted,
              instructions: "Lie on a flat bench, eyes under the bar, feet planted. Grip slightly wider than shoulders, squeeze shoulder blades together. Lower the bar under control to mid-chest, then press up and slightly back until arms are straight."),
        .init(name: "Dumbbell Bench Press", primary: .chest, secondary: [.triceps, .shoulders], equipment: .dumbbell, kind: .weighted,
              instructions: "Lie flat holding dumbbells over your chest. Lower them to the sides of your chest with elbows about 45° from your body, then press up until arms are extended."),
        .init(name: "Incline Dumbbell Press", primary: .chest, secondary: [.shoulders, .triceps], equipment: .dumbbell, kind: .weighted,
              instructions: "Set the bench to 30–45°. Press dumbbells from upper-chest level to straight arms, keeping shoulder blades pinned back. Lower slowly."),
        .init(name: "Cable Fly", primary: .chest, secondary: [.shoulders], equipment: .cable, kind: .weighted,
              instructions: "Set pulleys at shoulder height. With a slight elbow bend, bring the handles together in a wide arc in front of your chest, squeeze, then return under control."),
        .init(name: "Pec Deck Fly", primary: .chest, secondary: [.shoulders], equipment: .machine, kind: .weighted,
              instructions: "Sit with your back flat against the pad. Bring the handles together in front of you, pause, then let them open slowly until you feel a stretch."),
        .init(name: "Push-ups", primary: .chest, secondary: [.triceps, .shoulders, .core], equipment: .bodyweight, kind: .bodyweight,
              instructions: "Hands slightly wider than shoulders, body in a straight line. Lower your chest to just above the floor, then push back up without letting your hips sag."),

        // Back
        .init(name: "Lat Pulldown", primary: .back, secondary: [.biceps], equipment: .cable, kind: .weighted,
              instructions: "Grip the bar slightly wider than shoulders. Lean back slightly and pull the bar to your upper chest, driving elbows down. Return slowly to full stretch."),
        .init(name: "Seated Cable Row", primary: .back, secondary: [.biceps, .traps], equipment: .cable, kind: .weighted,
              instructions: "Sit tall with knees slightly bent. Pull the handle to your lower ribs, squeezing your shoulder blades, then extend arms under control without rounding your back."),
        .init(name: "Deadlift", primary: .back, secondary: [.hamstrings, .glutes, .traps, .forearms], equipment: .barbell, kind: .weighted,
              instructions: "Bar over mid-foot, hips back, flat back, grip just outside knees. Brace, push the floor away and stand tall, keeping the bar close. Lower by hinging at the hips."),
        .init(name: "Barbell Row", primary: .back, secondary: [.biceps, .traps], equipment: .barbell, kind: .weighted,
              instructions: "Hinge to about 45° with a flat back. Row the bar to your lower ribs, pause, and lower until arms are straight."),
        .init(name: "Pull-ups", primary: .back, secondary: [.biceps, .forearms], equipment: .bodyweight, kind: .bodyweight,
              instructions: "Hang with an overhand grip. Pull until your chin clears the bar, leading with the chest, then lower to a full hang."),
        .init(name: "Single-Arm Dumbbell Row", primary: .back, secondary: [.biceps], equipment: .dumbbell, kind: .weighted,
              instructions: "Support one hand and knee on a bench. Row the dumbbell toward your hip, keeping the torso still, then lower to a full stretch."),

        // Biceps
        .init(name: "Dumbbell Curl", primary: .biceps, secondary: [.forearms], equipment: .dumbbell, kind: .weighted,
              instructions: "Stand with dumbbells at your sides, palms forward. Curl up without swinging, keeping elbows by your sides, and lower slowly."),
        .init(name: "Hammer Curl", primary: .biceps, secondary: [.forearms], equipment: .dumbbell, kind: .weighted,
              instructions: "Hold dumbbells with palms facing each other. Curl up keeping the neutral grip, then lower under control."),
        .init(name: "Barbell Curl", primary: .biceps, secondary: [.forearms], equipment: .barbell, kind: .weighted,
              instructions: "Shoulder-width underhand grip. Curl the bar toward your shoulders keeping elbows fixed, then lower fully."),
        .init(name: "Preacher Curl", primary: .biceps, secondary: [.forearms], equipment: .machine, kind: .weighted,
              instructions: "Rest the backs of your arms on the preacher pad. Curl up, then lower slowly to nearly straight arms."),
        .init(name: "Cable Curl", primary: .biceps, secondary: [.forearms], equipment: .cable, kind: .weighted,
              instructions: "Face a low pulley holding a bar or handle. Curl up with elbows pinned to your sides and lower with control."),

        // Triceps
        .init(name: "Rope Pushdown", primary: .triceps, secondary: [], equipment: .cable, kind: .weighted,
              instructions: "Grip a rope on a high pulley. Keeping elbows at your sides, push down and spread the rope at the bottom, then let it rise slowly."),
        .init(name: "Overhead Triceps Extension", primary: .triceps, secondary: [], equipment: .dumbbell, kind: .weighted,
              instructions: "Hold one dumbbell overhead with both hands. Lower it behind your head by bending the elbows, then extend back up."),
        .init(name: "Skull Crushers", primary: .triceps, secondary: [], equipment: .barbell, kind: .weighted,
              instructions: "Lie on a bench holding an EZ-bar above your chest. Bend the elbows to lower it toward your forehead, then extend."),
        .init(name: "Triceps Dips", primary: .triceps, secondary: [.chest, .shoulders], equipment: .bodyweight, kind: .bodyweight,
              instructions: "Support yourself on parallel bars, body upright. Lower until elbows reach about 90°, then press back up."),

        // Shoulders
        .init(name: "Shoulder Press", primary: .shoulders, secondary: [.triceps], equipment: .dumbbell, kind: .weighted,
              instructions: "Seated or standing, press dumbbells from shoulder height to overhead without arching your lower back. Lower to ear level."),
        .init(name: "Lateral Raise", primary: .shoulders, secondary: [.traps], equipment: .dumbbell, kind: .weighted,
              instructions: "Raise dumbbells out to the sides to shoulder height with a slight elbow bend, leading with the elbows, then lower slowly."),
        .init(name: "Front Raise", primary: .shoulders, secondary: [], equipment: .dumbbell, kind: .weighted,
              instructions: "Raise the dumbbells in front of you to shoulder height with straight arms, then lower with control."),
        .init(name: "Reverse Fly", primary: .shoulders, secondary: [.back, .traps], equipment: .dumbbell, kind: .weighted,
              instructions: "Hinge forward with a flat back. Raise dumbbells out to the sides, squeezing your rear delts and upper back, then lower."),
        .init(name: "Arnold Press", primary: .shoulders, secondary: [.triceps], equipment: .dumbbell, kind: .weighted,
              instructions: "Start with dumbbells at shoulder height, palms facing you. Rotate palms forward as you press overhead; reverse on the way down."),

        // Legs
        .init(name: "Squat", primary: .quads, secondary: [.glutes, .hamstrings, .core], equipment: .barbell, kind: .weighted,
              instructions: "Bar on upper back, feet shoulder-width. Brace, sit down between your heels keeping your chest up, reach at least parallel, then drive up."),
        .init(name: "Leg Press", primary: .quads, secondary: [.glutes, .hamstrings], equipment: .machine, kind: .weighted,
              instructions: "Feet shoulder-width on the platform. Lower until knees reach about 90° without your lower back lifting, then press up without locking knees."),
        .init(name: "Leg Extension", primary: .quads, secondary: [], equipment: .machine, kind: .weighted,
              instructions: "Pad on lower shins. Extend your knees until legs are straight, squeeze, then lower slowly."),
        .init(name: "Leg Curl", primary: .hamstrings, secondary: [.calves], equipment: .machine, kind: .weighted,
              instructions: "Pad just above your heels. Curl your heels toward you, pause, then return slowly."),
        .init(name: "Romanian Deadlift", primary: .hamstrings, secondary: [.glutes, .back], equipment: .barbell, kind: .weighted,
              instructions: "Soft knees, push hips back while sliding the bar down your thighs until you feel a hamstring stretch, keeping your back flat. Drive hips forward to stand."),
        .init(name: "Calf Raise", primary: .calves, secondary: [], equipment: .machine, kind: .weighted,
              instructions: "Balls of feet on the platform. Rise as high as possible, pause, then lower into a full stretch."),
        .init(name: "Bulgarian Split Squat", primary: .quads, secondary: [.glutes, .hamstrings], equipment: .dumbbell, kind: .weighted,
              instructions: "Rear foot on a bench, front foot forward. Lower straight down until the front thigh is near parallel, then drive up. Log weight per dumbbell."),

        // Core
        .init(name: "Plank", primary: .core, secondary: [.shoulders], equipment: .bodyweight, kind: .duration,
              instructions: "Forearms on the floor, body straight from head to heels. Brace your abs and glutes and hold without letting hips drop."),
        .init(name: "Cable Crunch", primary: .core, secondary: [], equipment: .cable, kind: .weighted,
              instructions: "Kneel facing a high pulley holding a rope by your head. Crunch your ribs toward your hips, then return slowly."),
        .init(name: "Hanging Leg Raise", primary: .core, secondary: [.forearms], equipment: .bodyweight, kind: .bodyweight,
              instructions: "Hang from a bar. Raise your legs by curling your pelvis up, avoiding swinging, then lower under control."),
        .init(name: "Russian Twist", primary: .core, secondary: [], equipment: .bodyweight, kind: .bodyweight,
              instructions: "Sit leaning back with feet raised or planted. Rotate your torso side to side; count each side as one rep. Hold a weight to make it harder."),

        // Extra useful variations
        .init(name: "Assisted Pull-up", primary: .back, secondary: [.biceps], equipment: .machine, kind: .assisted,
              instructions: "Kneel or stand on the assist platform. Pull until your chin clears the bar. Log the assistance weight — less assistance means more strength."),
    ]

    /// Inserts any missing built-in exercises (by name). Safe to call on every launch.
    @MainActor
    static func seedIfNeeded(_ context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let names = Set(existing.map { $0.name.lowercased() })
        for e in entries where !names.contains(e.name.lowercased()) {
            context.insert(Exercise(name: e.name, primary: e.primary, secondary: e.secondary,
                                    equipment: e.equipment, kind: e.kind, instructions: e.instructions))
        }

        if !UserDefaults.standard.bool(forKey: SettingsKey.didSeed) {
            UserDefaults.standard.set(true, forKey: SettingsKey.didSeed)
            try? context.save()
            seedStarterPlan(context)
        }
        try? context.save()
    }

    /// The example weekly plan from the brief; fully editable afterwards.
    @MainActor
    static func seedStarterPlan(_ context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let routines = SplitTemplate.build(.broSplit, exercises: all, unit: AppSettings.unit, startingOrder: 0, in: context)
        // Mon Chest&Tri, Tue Back&Bi, Wed Legs, Thu Shoulders, Fri Upper, Sat/Sun rest
        let plan: [Int: Int] = [2: 0, 3: 1, 4: 2, 5: 3, 6: 4]
        for weekday in 1...7 {
            let routine = plan[weekday].flatMap { routines.indices.contains($0) ? routines[$0] : nil }
            context.insert(ScheduleEntry(weekday: weekday, routine: routine))
        }
    }
}

// MARK: - Split templates

enum SplitTemplate: String, CaseIterable, Identifiable {
    case pushPullLegs = "Push, Pull, Legs"
    case upperLower = "Upper / Lower"
    case fullBody = "Full Body"
    case broSplit = "Bro Split"

    var id: String { rawValue }

    /// Routine name → exercises (name, sets, repMin, repMax, rest).
    var routines: [(String, [(String, Int, Int, Int, Int)])] {
        switch self {
        case .pushPullLegs:
            return [
                ("Push", [("Barbell Bench Press", 3, 6, 10, 150), ("Incline Dumbbell Press", 3, 8, 12, 120),
                          ("Shoulder Press", 3, 8, 12, 120), ("Lateral Raise", 3, 12, 15, 60), ("Rope Pushdown", 3, 10, 15, 60)]),
                ("Pull", [("Deadlift", 3, 4, 6, 180), ("Lat Pulldown", 3, 8, 12, 90), ("Seated Cable Row", 3, 8, 12, 90),
                          ("Reverse Fly", 3, 12, 15, 60), ("Hammer Curl", 3, 10, 12, 60)]),
                ("Legs", [("Squat", 3, 6, 10, 180), ("Romanian Deadlift", 3, 8, 12, 120), ("Leg Press", 3, 10, 15, 120),
                          ("Leg Curl", 3, 10, 15, 60), ("Calf Raise", 4, 10, 15, 60)]),
            ]
        case .upperLower:
            return [
                ("Upper", [("Barbell Bench Press", 4, 6, 10, 150), ("Barbell Row", 4, 6, 10, 120), ("Shoulder Press", 3, 8, 12, 90),
                           ("Lat Pulldown", 3, 8, 12, 90), ("Dumbbell Curl", 2, 10, 12, 60), ("Rope Pushdown", 2, 10, 12, 60)]),
                ("Lower", [("Squat", 4, 6, 10, 180), ("Romanian Deadlift", 3, 8, 12, 120), ("Leg Extension", 3, 10, 15, 60),
                           ("Leg Curl", 3, 10, 15, 60), ("Calf Raise", 3, 10, 15, 60), ("Plank", 3, 30, 60, 60)]),
            ]
        case .fullBody:
            return [
                ("Full Body A", [("Squat", 3, 6, 10, 150), ("Barbell Bench Press", 3, 6, 10, 150), ("Barbell Row", 3, 8, 12, 90),
                                 ("Lateral Raise", 2, 12, 15, 60), ("Plank", 3, 30, 60, 60)]),
                ("Full Body B", [("Deadlift", 3, 4, 6, 180), ("Shoulder Press", 3, 8, 12, 120), ("Lat Pulldown", 3, 8, 12, 90),
                                 ("Leg Press", 3, 10, 15, 120), ("Hanging Leg Raise", 3, 8, 15, 60)]),
            ]
        case .broSplit:
            return [
                ("Chest & Triceps", [("Barbell Bench Press", 3, 6, 10, 150), ("Dumbbell Bench Press", 3, 8, 12, 120),
                                     ("Cable Fly", 3, 10, 15, 60), ("Rope Pushdown", 3, 10, 15, 60), ("Skull Crushers", 3, 8, 12, 60)]),
                ("Back & Biceps", [("Lat Pulldown", 3, 8, 12, 90), ("Seated Cable Row", 3, 8, 12, 90), ("Single-Arm Dumbbell Row", 3, 8, 12, 90),
                                   ("Dumbbell Curl", 3, 8, 12, 60), ("Hammer Curl", 3, 10, 12, 60)]),
                ("Legs", [("Squat", 3, 6, 10, 180), ("Leg Press", 3, 10, 15, 120), ("Leg Curl", 3, 10, 15, 60),
                          ("Leg Extension", 3, 10, 15, 60), ("Calf Raise", 4, 10, 15, 60)]),
                ("Shoulders", [("Shoulder Press", 3, 8, 12, 120), ("Lateral Raise", 4, 12, 15, 60), ("Front Raise", 3, 10, 12, 60),
                               ("Reverse Fly", 3, 12, 15, 60), ("Plank", 3, 30, 60, 60)]),
                ("Upper Body", [("Incline Dumbbell Press", 3, 8, 12, 120), ("Barbell Row", 3, 8, 12, 120), ("Arnold Press", 3, 8, 12, 90),
                                ("Pull-ups", 3, 6, 10, 120), ("Barbell Curl", 2, 10, 12, 60), ("Overhead Triceps Extension", 2, 10, 12, 60)]),
            ]
        }
    }

    @MainActor
    @discardableResult
    static func build(_ template: SplitTemplate, exercises: [Exercise], unit: WeightUnit,
                      startingOrder: Int, in context: ModelContext) -> [Routine] {
        let byName = Dictionary(exercises.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        var result: [Routine] = []
        for (i, (name, items)) in template.routines.enumerated() {
            let routine = Routine(name: name, splitName: template.rawValue, sortOrder: startingOrder + i)
            context.insert(routine)
            for (j, item) in items.enumerated() {
                guard let ex = byName[item.0.lowercased()] else { continue }
                let re = RoutineExercise(exercise: ex, order: j, targetSets: item.1, repMin: item.2, repMax: item.3,
                                         restSeconds: item.4)
                if ex.kind == .duration { re.targetDurationSeconds = item.3 }
                context.insert(re)
                re.routine = routine
            }
            result.append(routine)
        }
        return result
    }
}
