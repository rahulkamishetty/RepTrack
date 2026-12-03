import Foundation

// MARK: - Muscle groups

enum MuscleGroup: String, CaseIterable, Codable, Identifiable, Hashable {
    case chest, back, traps, shoulders, biceps, triceps, forearms, core, quads, hamstrings, glutes, calves

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .chest: "Chest"
        case .back: "Back"
        case .traps: "Traps"
        case .shoulders: "Shoulders"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .core: "Core"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .calves: "Calves"
        }
    }

    /// Library category used to group exercises (matches the way most lifters think about a split).
    var category: String {
        switch self {
        case .chest: "Chest"
        case .back, .traps: "Back"
        case .shoulders: "Shoulders"
        case .biceps, .forearms: "Biceps"
        case .triceps: "Triceps"
        case .quads, .hamstrings, .glutes, .calves: "Legs"
        case .core: "Core"
        }
    }

    static let categoryOrder = ["Chest", "Back", "Shoulders", "Biceps", "Triceps", "Legs", "Core"]
}

// MARK: - Equipment

enum Equipment: String, CaseIterable, Codable, Identifiable {
    case barbell, dumbbell, cable, machine, bodyweight, kettlebell, band, other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .cable: "Cable"
        case .machine: "Machine"
        case .bodyweight: "Bodyweight"
        case .kettlebell: "Kettlebell"
        case .band: "Band"
        case .other: "Other"
        }
    }

    /// Sensible default progression step for this equipment, in the given unit.
    func defaultIncrement(unit: WeightUnit) -> Double {
        switch (self, unit) {
        case (.barbell, .lbs): 5
        case (.barbell, .kg): 2.5
        case (.dumbbell, .lbs): 5
        case (.dumbbell, .kg): 2
        case (.cable, .lbs): 5
        case (.cable, .kg): 2.5
        case (.machine, .lbs): 10
        case (.machine, .kg): 5
        case (.kettlebell, .lbs): 9
        case (.kettlebell, .kg): 4
        case (_, .lbs): 5
        case (_, .kg): 2.5
        }
    }
}

// MARK: - How an exercise is measured

enum ExerciseKind: String, CaseIterable, Codable, Identifiable {
    /// External load × reps. Volume and estimated 1RM apply.
    case weighted
    /// Reps with body weight; the weight field is optional *added* load.
    case bodyweight
    /// Machine-assisted (e.g. assisted pull-up). The weight field is assistance, so lower is harder.
    case assisted
    /// Held for time (e.g. plank). The weight field is optional added load.
    case duration

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .weighted: "Weight × Reps"
        case .bodyweight: "Bodyweight"
        case .assisted: "Assisted"
        case .duration: "Timed"
        }
    }

    var weightLabel: String {
        switch self {
        case .weighted: "Weight"
        case .bodyweight, .duration: "Added"
        case .assisted: "Assist"
        }
    }

    var supportsVolumeAndOneRepMax: Bool { self == .weighted }
}

// MARK: - Set types

enum SetType: String, CaseIterable, Codable, Identifiable {
    case warmup, working, drop

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .warmup: "Warm-up"
        case .working: "Working"
        case .drop: "Drop set"
        }
    }

    /// Warm-ups never count toward volume, PRs or progression.
    var countsAsWork: Bool { self != .warmup }
}

// MARK: - Post-exercise feedback

enum EffortFeedback: String, CaseIterable, Codable, Identifiable {
    case easy, good, hard, discomfort

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .easy: "Easy"
        case .good: "Solid"
        case .hard: "Very hard"
        case .discomfort: "Pain / discomfort"
        }
    }

    var symbol: String {
        switch self {
        case .easy: "face.smiling"
        case .good: "hand.thumbsup"
        case .hard: "flame"
        case .discomfort: "bandage"
        }
    }

    /// Whether this feedback blocks any weight-increase recommendation.
    var blocksIncrease: Bool { self == .hard || self == .discomfort }
}

// MARK: - Units

enum WeightUnit: String, CaseIterable, Codable, Identifiable {
    case lbs, kg

    var id: String { rawValue }
    var symbol: String { rawValue }
    var lengthSymbol: String { self == .lbs ? "in" : "cm" }

    static let kgPerLb = 0.45359237
    static let cmPerInch = 2.54

    /// Factor to multiply a weight stored in `self` to express it in `other`.
    func weightFactor(to other: WeightUnit) -> Double {
        switch (self, other) {
        case (.lbs, .kg): Self.kgPerLb
        case (.kg, .lbs): 1 / Self.kgPerLb
        default: 1
        }
    }

    func lengthFactor(to other: WeightUnit) -> Double {
        switch (self, other) {
        case (.lbs, .kg): Self.cmPerInch
        case (.kg, .lbs): 1 / Self.cmPerInch
        default: 1
        }
    }
}

enum SessionStatus: String, Codable {
    case active, completed
}
