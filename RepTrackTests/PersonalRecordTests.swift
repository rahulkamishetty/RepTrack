import XCTest
@testable import RepTrack

final class PersonalRecordTests: XCTestCase {
    private let exerciseID = UUID()

    private func perf(_ sets: [PerformedSet], day: Int, kind: ExerciseKind = .weighted) -> ExercisePerformance {
        ExercisePerformance(sessionID: UUID(), exerciseID: exerciseID, exerciseName: "Bench Press",
                            date: Date(timeIntervalSince1970: Double(day) * 86_400), kind: kind,
                            repMin: 8, repMax: 12, effort: nil, sets: sets)
    }

    func testFirstSessionIsBaselineNotRecord() {
        let events = PRDetector.events(for: [perf([PerformedSet(weight: 100, reps: 10)], day: 1)])
        XCTAssertTrue(events.isEmpty)
    }

    func testHeavierWeightIsRecordWithPreviousBest() {
        let events = PRDetector.events(for: [
            perf([PerformedSet(weight: 100, reps: 10)], day: 1),
            perf([PerformedSet(weight: 110, reps: 8)], day: 8),
        ])
        let heaviest = events.first { $0.kind == .heaviestWeight }
        XCTAssertEqual(heaviest?.previous, 100)
        XCTAssertEqual(heaviest?.value, 110)
    }

    func testMoreRepsAtSameWeight() {
        let events = PRDetector.events(for: [
            perf([PerformedSet(weight: 100, reps: 8)], day: 1),
            perf([PerformedSet(weight: 100, reps: 10)], day: 8),
        ])
        let reps = events.first { $0.kind == .repsAtWeight }
        XCTAssertEqual(reps?.previous, 8)
        XCTAssertEqual(reps?.value, 10)
        XCTAssertEqual(reps?.atWeight, 100)
        XCTAssertTrue(events.contains { $0.kind == .estimatedOneRepMax })
    }

    func testWarmupsNeverSetRecords() {
        let events = PRDetector.events(for: [
            perf([PerformedSet(weight: 100, reps: 10)], day: 1),
            perf([PerformedSet(type: .warmup, weight: 150, reps: 10), PerformedSet(weight: 100, reps: 10)], day: 8),
        ])
        XCTAssertFalse(events.contains { $0.kind == .heaviestWeight })
    }

    func testRecomputesWhenHistoryChanges() {
        let a = perf([PerformedSet(weight: 100, reps: 10)], day: 1)
        let b = perf([PerformedSet(weight: 110, reps: 10)], day: 8)
        XCTAssertFalse(PRDetector.events(for: [a, b]).isEmpty)
        // Deleting the earlier workout makes the later one the baseline → no record.
        XCTAssertTrue(PRDetector.events(for: [b]).isEmpty)
    }

    func testLiveRecordDetection() {
        let bests = PRDetector.bests(for: [perf([PerformedSet(weight: 100, reps: 10)], day: 1)])
        let kinds = PRDetector.liveRecords(for: PerformedSet(weight: 105, reps: 10), kind: .weighted,
                                           bests: bests, sessionVolume: 1050)
        XCTAssertTrue(kinds.contains(.heaviestWeight))
        XCTAssertTrue(kinds.contains(.estimatedOneRepMax))
        XCTAssertTrue(PRDetector.liveRecords(for: PerformedSet(weight: 105, reps: 10), kind: .weighted,
                                             bests: PersonalBests(), sessionVolume: 0).isEmpty,
                      "No records without history")
        XCTAssertTrue(PRDetector.liveRecords(for: PerformedSet(type: .warmup, weight: 200, reps: 10), kind: .weighted,
                                             bests: bests, sessionVolume: 0).isEmpty)
    }

    func testBodyweightAndAssistedAndDuration() {
        let bw = PRDetector.events(for: [
            perf([PerformedSet(weight: 0, reps: 8)], day: 1, kind: .bodyweight),
            perf([PerformedSet(weight: 0, reps: 11)], day: 8, kind: .bodyweight),
        ])
        XCTAssertEqual(bw.map(\.kind), [.mostReps])

        let assisted = PRDetector.events(for: [
            perf([PerformedSet(weight: 50, reps: 8)], day: 1, kind: .assisted),
            perf([PerformedSet(weight: 40, reps: 8)], day: 8, kind: .assisted),
        ])
        XCTAssertTrue(assisted.contains { $0.kind == .leastAssistance && $0.value == 40 })
        XCTAssertFalse(assisted.contains { $0.kind == .heaviestWeight })

        let hold = PRDetector.events(for: [
            perf([PerformedSet(weight: 0, reps: 0, durationSeconds: 45)], day: 1, kind: .duration),
            perf([PerformedSet(weight: 0, reps: 0, durationSeconds: 60)], day: 8, kind: .duration),
        ])
        XCTAssertEqual(hold.map(\.kind), [.longestHold])
    }
}
