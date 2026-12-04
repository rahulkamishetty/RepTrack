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
        let builtInNames = Set(entries.map { $0.name.lowercased() })
        // Older installs didn't record which built-in each exercise came from; fill that in by name.
        for ex in existing where !ex.isCustom && ex.libraryKey.isEmpty && builtInNames.contains(ex.name.lowercased()) {
            ex.libraryKey = ex.name
        }
        // An exercise the user renamed or deleted still holds its built-in key, so it isn't re-added.
        let known = Set(existing.flatMap { [$0.name.lowercased(), $0.libraryKey.lowercased()] })
        for e in entries where !known.contains(e.name.lowercased()) {
            let ex = Exercise(name: e.name, primary: e.primary, secondary: e.secondary,
                              equipment: e.equipment, kind: e.kind, instructions: e.instructions)
            ex.libraryKey = e.name
            context.insert(ex)
        }

        UserDefaults.standard.set(true, forKey: SettingsKey.didSeed)
        try? context.save()
        // New installs, and upgrades from the old version that never set up any days,
        // get the starter week. Days the user already made are never touched.
        if (try? context.fetchCount(FetchDescriptor<Routine>())) == 0 {
            seedStarterPlan(context)
        }
        try? context.save()
    }

    /// Starter week: Mon Chest, Tue Back, Wed Legs, Thu Shoulders, Fri Arms, weekend rest.
    /// Everything is editable in the app.
    @MainActor
    static func seedStarterPlan(_ context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let byName = Dictionary(all.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        let days: [(String, Int, [MuscleGroup], [(String, Int)])] = [
            ("Chest", 2, [.chest], [("Barbell Bench Press", 3), ("Incline Dumbbell Press", 3), ("Cable Fly", 3), ("Pec Deck Fly", 3)]),
            ("Back", 3, [.back], [("Lat Pulldown", 3), ("Seated Cable Row", 3), ("Single-Arm Dumbbell Row", 3), ("Barbell Row", 3)]),
            ("Legs", 4, [.quads, .hamstrings, .glutes, .calves],
             [("Squat", 3), ("Leg Press", 3), ("Leg Curl", 3), ("Leg Extension", 3), ("Calf Raise", 4)]),
            ("Shoulders", 5, [.shoulders], [("Shoulder Press", 3), ("Lateral Raise", 4), ("Front Raise", 3), ("Reverse Fly", 3)]),
            ("Arms", 6, [.biceps, .triceps], [("Dumbbell Curl", 3), ("Hammer Curl", 3), ("Rope Pushdown", 3), ("Overhead Triceps Extension", 3)]),
        ]
        var scheduled: [Int: Routine] = [:]
        for (i, (name, weekday, muscles, items)) in days.enumerated() {
            let routine = Routine(name: name, sortOrder: i)
            routine.targetMuscles = muscles
            context.insert(routine)
            for (j, (exName, sets)) in items.enumerated() {
                guard let ex = byName[exName.lowercased()] else { continue }
                let re = RoutineExercise(exercise: ex, order: j, targetSets: sets)
                context.insert(re)
                re.routine = routine
            }
            scheduled[weekday] = routine
        }
        let existing = (try? context.fetch(FetchDescriptor<ScheduleEntry>())) ?? []
        for weekday in 1...7 {
            if let entry = existing.first(where: { $0.weekday == weekday }) {
                if entry.routine == nil { entry.routine = scheduled[weekday] }
            } else {
                context.insert(ScheduleEntry(weekday: weekday, routine: scheduled[weekday]))
            }
        }
    }
}
