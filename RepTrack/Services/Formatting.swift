import Foundation

enum Fmt {
    /// "45", "47.5", "20.41" — trims trailing zeros, at most 2 decimals.
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }

    static func weight(_ value: Double, _ unit: WeightUnit) -> String {
        "\(number(value)) \(unit.symbol)"
    }

    /// Large volumes: "12,450 lbs" or "1.2M lbs".
    static func volume(_ value: Double, _ unit: WeightUnit) -> String {
        let text = value >= 1_000_000
            ? value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
            : value.formatted(.number.precision(.fractionLength(0)))
        return "\(text) \(unit.symbol)"
    }

    static func percent(_ value: Double) -> String {
        let sign = value > 0 ? "+" : ""
        return sign + value.formatted(.number.precision(.fractionLength(0...1))) + "%"
    }

    static func seconds(_ total: Int) -> String {
        total >= 60 ? String(format: "%d:%02d", total / 60, total % 60) : "\(total)s"
    }

    static func duration(_ interval: TimeInterval) -> String {
        let total = Int(interval)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    static func shortDuration(_ interval: TimeInterval) -> String {
        let minutes = Int(interval / 60)
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }

    /// "40 lbs × 12", "BW × 10", "+10 lbs × 8", "45s", "Assist 30 lbs × 8".
    static func set(_ set: PerformedSet, kind: ExerciseKind, unit: WeightUnit) -> String {
        switch kind {
        case .weighted:
            return "\(weight(set.weight, unit)) × \(set.reps)"
        case .bodyweight:
            return set.weight > 0 ? "+\(weight(set.weight, unit)) × \(set.reps)" : "BW × \(set.reps)"
        case .assisted:
            return "−\(weight(set.weight, unit)) × \(set.reps)"
        case .duration:
            return set.weight > 0 ? "\(seconds(set.durationSeconds)) +\(weight(set.weight, unit))" : seconds(set.durationSeconds)
        }
    }
}

/// UserDefaults keys used with @AppStorage throughout the app.
enum SettingsKey {
    static let weightUnit = "weightUnit"
    static let weeklyTarget = "weeklyTarget"
    static let firstWeekday = "firstWeekday"
    static let autoStartRest = "autoStartRest"
    static let defaultRest = "defaultRest"
    static let restNotifications = "restNotifications"
    static let haptics = "hapticsEnabled"
    static let showRPE = "showRPE"
    static let iCloudSync = "iCloudSync"
    static let userName = "userName"
    static let lockPhotos = "lockPhotos"
    static let didSeed = "didSeedLibrary"

    static func increment(_ equipment: Equipment) -> String { "increment.\(equipment.rawValue)" }
}

enum AppSettings {
    static var defaults: UserDefaults { .standard }

    static var unit: WeightUnit {
        WeightUnit(rawValue: defaults.string(forKey: SettingsKey.weightUnit) ?? "") ?? .lbs
    }

    static var firstWeekday: Int {
        let v = defaults.integer(forKey: SettingsKey.firstWeekday)
        return (1...7).contains(v) ? v : 2
    }

    static var hapticsEnabled: Bool {
        defaults.object(forKey: SettingsKey.haptics) as? Bool ?? true
    }

    static func increment(for exercise: Exercise?) -> Double {
        if let o = exercise?.incrementOverride, o > 0 { return o }
        let eq = exercise?.equipment ?? .barbell
        let stored = defaults.double(forKey: SettingsKey.increment(eq))
        return stored > 0 ? stored : eq.defaultIncrement(unit: unit)
    }
}
