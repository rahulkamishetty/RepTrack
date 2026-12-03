import Foundation

enum PRKind: String, CaseIterable, Codable, Identifiable {
    case heaviestWeight, estimatedOneRepMax, repsAtWeight, volume, mostReps, longestHold, leastAssistance

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .heaviestWeight: "Heaviest weight"
        case .estimatedOneRepMax: "Est. 1RM"
        case .repsAtWeight: "Most reps at weight"
        case .volume: "Exercise volume"
        case .mostReps: "Most reps"
        case .longestHold: "Longest hold"
        case .leastAssistance: "Least assistance"
        }
    }
}

struct PersonalRecordEvent: Identifiable, Hashable {
    var id = UUID()
    var exerciseID: UUID?
    var exerciseName: String
    var sessionID: UUID
    var date: Date
    var kind: PRKind
    var previous: Double
    var value: Double
    /// For `.repsAtWeight`: the weight the reps were achieved at.
    var atWeight: Double?

    func describe(unit: WeightUnit) -> (previous: String, new: String) {
        switch kind {
        case .heaviestWeight, .estimatedOneRepMax, .volume, .leastAssistance:
            ("\(Fmt.number(previous)) \(unit.symbol)", "\(Fmt.number(value)) \(unit.symbol)")
        case .repsAtWeight:
            ("\(Int(previous)) reps @ \(Fmt.number(atWeight ?? 0)) \(unit.symbol)",
             "\(Int(value)) reps @ \(Fmt.number(atWeight ?? 0)) \(unit.symbol)")
        case .mostReps:
            ("\(Int(previous)) reps", "\(Int(value)) reps")
        case .longestHold:
            (Fmt.seconds(Int(previous)), Fmt.seconds(Int(value)))
        }
    }
}

/// Running best values for one exercise.
struct PersonalBests: Equatable {
    var heaviest: Double?
    var oneRepMax: Double?
    var volume: Double?
    var mostReps: Int?
    var longestHold: Int?
    var leastAssistance: Double?
    /// Weight (×100, to avoid floating-point keys) → most reps achieved at it.
    var repsAtWeight: [Int: Int] = [:]

    var isEmpty: Bool { self == PersonalBests() }

    static func key(_ weight: Double) -> Int { Int((weight * 100).rounded()) }
}

/// Personal records are always derived from history rather than stored, so editing or deleting
/// a past workout automatically recalculates them.
enum PRDetector {
    /// Replays an exercise's history in date order. The first session sets the baseline and is
    /// not celebrated; each later improvement emits an event.
    static func events(for history: [ExercisePerformance]) -> [PersonalRecordEvent] {
        var bests = PersonalBests()
        var events: [PersonalRecordEvent] = []
        for perf in history.sorted(by: { $0.date < $1.date }) {
            let isBaseline = bests.isEmpty
            let found = compare(perf, against: bests)
            if !isBaseline {
                events += found.map { kind, previous, value, atWeight in
                    PersonalRecordEvent(exerciseID: perf.exerciseID, exerciseName: perf.exerciseName,
                                        sessionID: perf.sessionID, date: perf.date, kind: kind,
                                        previous: previous, value: value, atWeight: atWeight)
                }
            }
            bests = merge(bests, perf)
        }
        return events
    }

    static func bests(for history: [ExercisePerformance]) -> PersonalBests {
        history.reduce(PersonalBests()) { merge($0, $1) }
    }

    /// Records a single just-completed set would break (used live during a workout).
    /// `sessionVolume` is this exercise's volume so far in the current workout, including the set.
    static func liveRecords(for set: PerformedSet, kind: ExerciseKind, bests: PersonalBests,
                            sessionVolume: Double) -> [PRKind] {
        guard set.type.countsAsWork, !bests.isEmpty else { return [] }
        var out: [PRKind] = []
        switch kind {
        case .weighted:
            if let h = bests.heaviest, set.weight > h, set.reps > 0 { out.append(.heaviestWeight) }
            if let best = bests.oneRepMax,
               let e = StrengthMath.estimatedOneRepMax(weight: set.weight, reps: set.reps), e > best + 0.0001 {
                out.append(.estimatedOneRepMax)
            }
            if let prior = bests.repsAtWeight[PersonalBests.key(set.weight)], set.reps > prior {
                out.append(.repsAtWeight)
            }
            if let v = bests.volume, sessionVolume > v { out.append(.volume) }
        case .bodyweight:
            if let m = bests.mostReps, set.reps > m { out.append(.mostReps) }
            if set.weight > 0, let h = bests.heaviest, set.weight > h { out.append(.heaviestWeight) }
        case .assisted:
            if let a = bests.leastAssistance, set.weight < a, set.reps > 0 { out.append(.leastAssistance) }
            if let m = bests.mostReps, set.reps > m { out.append(.mostReps) }
        case .duration:
            if let l = bests.longestHold, set.durationSeconds > l { out.append(.longestHold) }
        }
        return out
    }

    // MARK: - Internals

    private typealias Found = (PRKind, Double, Double, Double?)

    private static func compare(_ perf: ExercisePerformance, against b: PersonalBests) -> [Found] {
        let work = perf.workSets
        guard !work.isEmpty else { return [] }
        var found: [Found] = []
        switch perf.kind {
        case .weighted:
            let heaviest = work.filter { $0.reps > 0 }.map(\.weight).max() ?? 0
            if let h = b.heaviest, heaviest > h { found.append((.heaviestWeight, h, heaviest, nil)) }
            if let e = perf.estimatedOneRepMax, let best = b.oneRepMax, e > best + 0.0001 {
                found.append((.estimatedOneRepMax, best, e, nil))
            }
            if let v = b.volume, perf.volume > v { found.append((.volume, v, perf.volume, nil)) }
            // Most reps at a weight already lifted before (new weights are covered by "heaviest").
            var bestAt: [Int: (Double, Int)] = [:]
            for s in work where s.weight > 0 {
                let k = PersonalBests.key(s.weight)
                if s.reps > (bestAt[k]?.1 ?? 0) { bestAt[k] = (s.weight, s.reps) }
            }
            for (k, (w, reps)) in bestAt.sorted(by: { $0.key > $1.key }) {
                if let prior = b.repsAtWeight[k], reps > prior {
                    found.append((.repsAtWeight, Double(prior), Double(reps), w))
                    break // one per session is enough — avoids a flood of near-duplicate records
                }
            }
        case .bodyweight:
            let reps = work.map(\.reps).max() ?? 0
            if let m = b.mostReps, reps > m { found.append((.mostReps, Double(m), Double(reps), nil)) }
            let added = work.map(\.weight).max() ?? 0
            if added > 0, let h = b.heaviest, added > h { found.append((.heaviestWeight, h, added, nil)) }
        case .assisted:
            let least = work.filter { $0.reps > 0 }.map(\.weight).min()
            if let least, let a = b.leastAssistance, least < a { found.append((.leastAssistance, a, least, nil)) }
            let reps = work.map(\.reps).max() ?? 0
            if let m = b.mostReps, reps > m { found.append((.mostReps, Double(m), Double(reps), nil)) }
        case .duration:
            if let l = b.longestHold, perf.longestHold > l {
                found.append((.longestHold, Double(l), Double(perf.longestHold), nil))
            }
        }
        return found
    }

    static func merge(_ bests: PersonalBests, _ perf: ExercisePerformance) -> PersonalBests {
        var b = bests
        let work = perf.workSets
        guard !work.isEmpty else { return b }
        let loaded = work.filter { $0.reps > 0 || $0.durationSeconds > 0 }
        if let h = loaded.map(\.weight).max(), perf.kind != .assisted, h > 0 || perf.kind == .weighted {
            b.heaviest = max(b.heaviest ?? 0, h)
        }
        if perf.kind == .bodyweight, b.heaviest == nil { b.heaviest = 0 }
        if let e = perf.estimatedOneRepMax { b.oneRepMax = max(b.oneRepMax ?? 0, e) }
        if perf.kind.supportsVolumeAndOneRepMax { b.volume = max(b.volume ?? 0, perf.volume) }
        if let r = work.map(\.reps).max() { b.mostReps = max(b.mostReps ?? 0, r) }
        if perf.kind == .duration { b.longestHold = max(b.longestHold ?? 0, perf.longestHold) }
        if perf.kind == .assisted, let least = loaded.map(\.weight).min() {
            b.leastAssistance = min(b.leastAssistance ?? .greatestFiniteMagnitude, least)
        }
        for s in work where s.weight > 0 {
            let k = PersonalBests.key(s.weight)
            b.repsAtWeight[k] = max(b.repsAtWeight[k] ?? 0, s.reps)
        }
        return b
    }
}
