import Foundation

/// A suggestion for the next workout. Never applied automatically: the user taps "Apply".
struct Recommendation: Equatable {
    enum Action: String, Equatable {
        case firstTime, increase, addReps, maintain, reduce, recover
    }

    var action: Action
    /// Suggested load (weight / added load / assistance, in the user's unit). nil = no change to suggest.
    var weight: Double?
    var repMin: Int
    var repMax: Int
    /// Suggested hold time for timed exercises.
    var durationSeconds: Int?
    var headline: String
    var explanation: String
    var plateauDetected: Bool = false

    var symbol: String {
        switch action {
        case .firstTime: "sparkles"
        case .increase: "arrow.up.circle.fill"
        case .addReps: "plus.circle.fill"
        case .maintain: "equal.circle.fill"
        case .reduce: "arrow.down.circle.fill"
        case .recover: "bed.double.circle.fill"
        }
    }
}

/// Rule-based progressive overload. No network, no ML — every output carries its reason.
enum ProgressionEngine {
    struct Input {
        var kind: ExerciseKind
        var repMin: Int
        var repMax: Int
        /// Progression step in the user's unit.
        var increment: Double
        var unit: WeightUnit
        /// Completed history for this exercise, oldest first.
        var history: [ExercisePerformance]
    }

    /// Average RPE at or above this is treated as "not manageable" and blocks increases.
    static let highEffortRPE = 9.5
    /// Number of most-recent sessions inspected for a plateau.
    static let plateauWindow = 3

    static func recommend(_ input: Input) -> Recommendation {
        let repMin = max(1, min(input.repMin, input.repMax))
        let repMax = max(input.repMin, input.repMax)
        let u = input.unit.symbol

        guard let last = input.history.last else {
            return Recommendation(
                action: .firstTime, weight: nil, repMin: repMin, repMax: repMax, durationSeconds: nil,
                headline: "First time logging this exercise",
                explanation: "Pick a load you can lift for \(repMin)–\(repMax) reps with good form. This session becomes your baseline.")
        }

        var working = last.workingSets
        if working.isEmpty { working = last.workSets }
        guard !working.isEmpty else {
            return Recommendation(
                action: .firstTime, weight: nil, repMin: repMin, repMax: repMax, durationSeconds: nil,
                headline: "No working sets last time",
                explanation: "Your last session only had warm-ups logged, so there is nothing to progress from yet.")
        }

        let plateau = detectPlateau(input.history)
        let plateauNote = " Your best performance hasn't improved over your last \(plateauWindow) sessions — consider reviewing sleep and recovery, technique, rest periods between sets, or training volume (a lighter deload week can help)."

        // Effort gates: user-reported difficulty or very high RPE never yields an increase.
        let rpes = working.compactMap(\.rpe)
        let avgRPE = rpes.isEmpty ? nil : rpes.reduce(0, +) / Double(rpes.count)
        let topWeight = topLoad(working, kind: input.kind)

        if last.effort == .discomfort {
            let lighter = input.kind == .assisted ? topWeight + input.increment : max(0, topWeight - input.increment)
            return Recommendation(
                action: .recover, weight: input.kind == .weighted || input.kind == .assisted ? lighter : nil,
                repMin: repMin, repMax: repMax, durationSeconds: nil,
                headline: "Go lighter — you reported discomfort",
                explanation: "You flagged pain or discomfort last time, so no increase is suggested. Use a lighter load or skip the movement if it persists, and consider asking a qualified professional.",
                plateauDetected: false)
        }
        if last.effort == .hard || (avgRPE ?? 0) >= highEffortRPE {
            let reason = last.effort == .hard ? "you rated it very hard" : String(format: "average RPE was %.1f", avgRPE ?? 0)
            return Recommendation(
                action: .maintain, weight: input.kind == .duration ? nil : topWeight, repMin: repMin, repMax: repMax,
                durationSeconds: nil,
                headline: "Keep the same load",
                explanation: "Last session was near your limit (\(reason)). Repeat \(fmt(topWeight)) \(u) and aim for cleaner, more controlled reps before adding weight.",
                plateauDetected: plateau)
        }

        let reps = working.map(\.reps)
        let allAtTop = reps.allSatisfy { $0 >= repMax }
        let anyBelow = reps.contains { $0 < repMin }

        switch input.kind {
        case .duration:
            let best = working.map(\.durationSeconds).max() ?? 0
            let next = best + (best >= 60 ? 10 : 5)
            return Recommendation(
                action: .addReps, weight: nil, repMin: repMin, repMax: repMax, durationSeconds: next,
                headline: "Try \(next)s holds",
                explanation: "Your longest hold was \(best)s. Add a few seconds per set while keeping good position.",
                plateauDetected: false)

        case .assisted:
            if allAtTop {
                let next = max(0, topWeight - input.increment)
                return Recommendation(
                    action: .increase, weight: next, repMin: repMin, repMax: min(repMax, repMin + 2), durationSeconds: nil,
                    headline: "Use less assistance: \(fmt(next)) \(u)",
                    explanation: "All \(working.count) working sets reached \(repMax) reps with \(fmt(topWeight)) \(u) assistance. Lower the assistance one step and aim for \(repMin)–\(min(repMax, repMin + 2)) reps.")
            }
            return withinOrBelow(input: input, working: working, topWeight: topWeight, anyBelow: anyBelow,
                                 repMin: repMin, repMax: repMax, plateau: false, plateauNote: "")

        case .bodyweight:
            if allAtTop {
                if topWeight > 0 {
                    let next = topWeight + input.increment
                    return Recommendation(
                        action: .increase, weight: next, repMin: repMin, repMax: min(repMax, repMin + 2), durationSeconds: nil,
                        headline: "Consider +\(fmt(input.increment)) \(u) added load",
                        explanation: "Every working set hit \(repMax) reps with +\(fmt(topWeight)) \(u). Try +\(fmt(next)) \(u) for \(repMin)–\(min(repMax, repMin + 2)) reps.")
                }
                return Recommendation(
                    action: .increase, weight: nil, repMin: repMin, repMax: repMax, durationSeconds: nil,
                    headline: "Ready for more challenge",
                    explanation: "Every working set hit \(repMax) reps. Add a few reps, slow the tempo, or add \(fmt(input.increment)) \(u) of load (belt or vest) if you have it.")
            }
            return withinOrBelow(input: input, working: working, topWeight: topWeight, anyBelow: anyBelow,
                                 repMin: repMin, repMax: repMax, plateau: false, plateauNote: "")

        case .weighted:
            if allAtTop {
                let next = StrengthMath.roundToStep(topWeight + input.increment, step: 0.5)
                let newMax = min(repMax, repMin + 2)
                return Recommendation(
                    action: .increase, weight: next, repMin: repMin, repMax: newMax, durationSeconds: nil,
                    headline: "Consider \(fmt(next)) \(u) for \(repMin)–\(newMax) reps",
                    explanation: "All \(working.count) working sets reached \(repMax) reps at \(fmt(topWeight)) \(u), the top of your \(repMin)–\(repMax) range. A small increase of \(fmt(input.increment)) \(u) keeps progress steady.")
            }
            return withinOrBelow(input: input, working: working, topWeight: topWeight, anyBelow: anyBelow,
                                 repMin: repMin, repMax: repMax, plateau: plateau, plateauNote: plateauNote)
        }
    }

    // MARK: - Helpers

    private static func withinOrBelow(input: Input, working: [PerformedSet], topWeight: Double, anyBelow: Bool,
                                      repMin: Int, repMax: Int, plateau: Bool, plateauNote: String) -> Recommendation {
        let u = input.unit.symbol
        let loadText = input.kind == .bodyweight && topWeight == 0 ? "bodyweight" : "\(fmt(topWeight)) \(u)"

        if anyBelow {
            // Missing the range twice in a row at the same or higher load → step back.
            let previous = input.history.dropLast().last
            let missedBefore: Bool = {
                guard let previous else { return false }
                let prevWorking = previous.workingSets.isEmpty ? previous.workSets : previous.workingSets
                guard !prevWorking.isEmpty else { return false }
                let prevTop = topLoad(prevWorking, kind: input.kind)
                let sameOrHarder = input.kind == .assisted ? prevTop <= topWeight : prevTop >= topWeight
                return sameOrHarder && prevWorking.contains { $0.reps < repMin }
            }()
            if missedBefore, input.kind == .weighted || input.kind == .assisted {
                let next = input.kind == .assisted ? topWeight + input.increment : max(0, topWeight - input.increment)
                return Recommendation(
                    action: .reduce, weight: next, repMin: repMin, repMax: repMax, durationSeconds: nil,
                    headline: "Consider \(fmt(next)) \(u)",
                    explanation: "Reps fell below \(repMin) in your last two sessions at \(loadText). A slightly \(input.kind == .assisted ? "more assisted" : "lighter") load should get you back in the \(repMin)–\(repMax) range — this is a normal adjustment, not a setback." + (plateau ? plateauNote : ""),
                    plateauDetected: plateau)
            }
            return Recommendation(
                action: .maintain, weight: input.kind == .bodyweight && topWeight == 0 ? nil : topWeight,
                repMin: repMin, repMax: repMax, durationSeconds: nil,
                headline: "Stay at \(loadText)",
                explanation: "Some sets fell below \(repMin) reps last time. Keep the load and aim to get every set into the \(repMin)–\(repMax) range." + (plateau ? plateauNote : ""),
                plateauDetected: plateau)
        }

        let lowest = working.map(\.reps).min() ?? repMin
        let goal = min(repMax, lowest + 1)
        return Recommendation(
            action: .addReps, weight: input.kind == .bodyweight && topWeight == 0 ? nil : topWeight,
            repMin: goal, repMax: repMax, durationSeconds: nil,
            headline: "Same load, aim for \(goal)+ reps",
            explanation: "You're within your \(repMin)–\(repMax) range at \(loadText). Keep the load and add a rep where you can; once every set reaches \(repMax), increase the weight." + (plateau ? plateauNote : ""),
            plateauDetected: plateau)
    }

    /// The load that represents the session: heaviest working load, or least assistance.
    static func topLoad(_ sets: [PerformedSet], kind: ExerciseKind) -> Double {
        kind == .assisted ? (sets.map(\.weight).min() ?? 0) : (sets.map(\.weight).max() ?? 0)
    }

    /// Plateau: with at least `plateauWindow + 1` sessions, the best e1RM of the most recent
    /// window is not higher than the best before it.
    static func detectPlateau(_ history: [ExercisePerformance]) -> Bool {
        guard history.count > plateauWindow else { return false }
        let scores = history.map { $0.estimatedOneRepMax ?? 0 }
        guard scores.allSatisfy({ $0 > 0 }) else { return false }
        let recent = scores.suffix(plateauWindow).max() ?? 0
        let before = scores.dropLast(plateauWindow).max() ?? 0
        return recent <= before
    }

    static func fmt(_ value: Double) -> String { Fmt.number(value) }
}
