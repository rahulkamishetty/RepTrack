import XCTest
@testable import RepTrack

final class ProgressionEngineTests: XCTestCase {
    private func perf(_ reps: [Int], weight: Double = 100, kind: ExerciseKind = .weighted, daysAgo: Int = 7,
                      effort: EffortFeedback? = nil, rpe: Double? = nil) -> ExercisePerformance {
        ExercisePerformance(
            sessionID: UUID(), exerciseID: UUID(), exerciseName: "Bench Press",
            date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now)!,
            kind: kind, repMin: 8, repMax: 12, effort: effort,
            sets: reps.map { PerformedSet(type: .working, weight: weight, reps: $0, rpe: rpe) })
    }

    private func recommend(_ history: [ExercisePerformance], kind: ExerciseKind = .weighted,
                           increment: Double = 5) -> Recommendation {
        ProgressionEngine.recommend(.init(kind: kind, repMin: 8, repMax: 12, increment: increment, unit: .lbs, history: history))
    }

    func testNoHistoryIsFirstTime() {
        let r = recommend([])
        XCTAssertEqual(r.action, .firstTime)
        XCTAssertNil(r.weight)
    }

    /// The example from the brief: 100 lbs × 12 on all working sets in an 8–12 range → 105 lbs for 8–10.
    func testAllSetsAtTopOfRangeSuggestsSmallIncrease() {
        let r = recommend([perf([12, 12, 12])])
        XCTAssertEqual(r.action, .increase)
        XCTAssertEqual(r.weight, 105)
        XCTAssertEqual(r.repMin, 8)
        XCTAssertEqual(r.repMax, 10)
        XCTAssertFalse(r.explanation.isEmpty)
    }

    func testWithinRangeKeepsWeightAndAddsReps() {
        let r = recommend([perf([10, 10, 9])])
        XCTAssertEqual(r.action, .addReps)
        XCTAssertEqual(r.weight, 100)
        XCTAssertEqual(r.repMin, 10, "Aim one rep above the weakest set")
    }

    func testBelowRangeOnceMaintains() {
        let r = recommend([perf([9, 7, 6])])
        XCTAssertEqual(r.action, .maintain)
        XCTAssertEqual(r.weight, 100)
    }

    func testBelowRangeTwiceSuggestsReduction() {
        let r = recommend([perf([8, 7, 6], daysAgo: 14), perf([8, 7, 6], daysAgo: 7)])
        XCTAssertEqual(r.action, .reduce)
        XCTAssertEqual(r.weight, 95)
    }

    func testHardEffortBlocksIncrease() {
        let r = recommend([perf([12, 12, 12], effort: .hard)])
        XCTAssertEqual(r.action, .maintain)
        XCTAssertEqual(r.weight, 100)
    }

    func testDiscomfortNeverIncreases() {
        let r = recommend([perf([12, 12, 12], effort: .discomfort)])
        XCTAssertEqual(r.action, .recover)
        XCTAssertLessThan(r.weight ?? 0, 100)
    }

    func testVeryHighRPEBlocksIncrease() {
        let r = recommend([perf([12, 12, 12], rpe: 10)])
        XCTAssertNotEqual(r.action, .increase)
    }

    func testWarmupsIgnored() {
        var p = perf([12, 12, 12])
        p.sets.insert(PerformedSet(type: .warmup, weight: 45, reps: 5), at: 0)
        XCTAssertEqual(recommend([p]).action, .increase)
    }

    func testConfigurableIncrement() {
        XCTAssertEqual(recommend([perf([12, 12, 12])], increment: 2.5).weight, 102.5)
    }

    func testPlateauDetection() {
        let flat = (0..<5).map { perf([10, 10, 10], daysAgo: 35 - $0 * 7) }
        XCTAssertTrue(ProgressionEngine.detectPlateau(flat))
        let r = recommend(flat)
        XCTAssertTrue(r.plateauDetected)
        XCTAssertTrue(r.explanation.contains("recovery"))

        let improving = (0..<5).map { perf([10, 10, 10], weight: 100 + Double($0) * 5, daysAgo: 35 - $0 * 7) }
        XCTAssertFalse(ProgressionEngine.detectPlateau(improving))
    }

    func testAssistedReducesAssistance() {
        let r = recommend([perf([12, 12, 12], weight: 50, kind: .assisted)], kind: .assisted)
        XCTAssertEqual(r.action, .increase)
        XCTAssertEqual(r.weight, 45, "Less assistance = progress")
    }

    func testBodyweightWithoutLoadSuggestsMoreChallenge() {
        let r = recommend([perf([12, 12, 12], weight: 0, kind: .bodyweight)], kind: .bodyweight)
        XCTAssertEqual(r.action, .increase)
        XCTAssertNil(r.weight)
    }

    func testDurationSuggestsLongerHold() {
        let p = ExercisePerformance(sessionID: UUID(), exerciseID: UUID(), exerciseName: "Plank", date: .now,
                                    kind: .duration, repMin: 30, repMax: 60, effort: nil,
                                    sets: [PerformedSet(weight: 0, reps: 0, durationSeconds: 45)])
        let r = ProgressionEngine.recommend(.init(kind: .duration, repMin: 30, repMax: 60, increment: 5, unit: .lbs, history: [p]))
        XCTAssertEqual(r.durationSeconds, 50)
    }
}
