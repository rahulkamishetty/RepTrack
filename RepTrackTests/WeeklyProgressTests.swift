import XCTest
@testable import RepTrack

@MainActor
final class WeeklyProgressTests: XCTestCase {
    private let stats = TrainingStats(firstWeekday: 2)

    func testWeekBoundariesStartMonday() {
        let wed = TestSupport.date(2026, 11, 25)
        XCTAssertEqual(stats.weekStart(wed), Calendar.current.startOfDay(for: TestSupport.date(2026, 11, 23)))
        XCTAssertEqual(stats.days(ofWeekContaining: wed).count, 7)
        XCTAssertEqual(stats.orderedWeekdays, [2, 3, 4, 5, 6, 7, 1])
        XCTAssertEqual(TrainingStats(firstWeekday: 1).orderedWeekdays.first, 1)
    }

    func testBestWeightPerWeekAndChange() {
        let bench = TestSupport.bench(), row = TestSupport.row()
        let sessions = [
            TestSupport.session(nil, date: TestSupport.date(2026, 11, 10), [(bench, [PerformedSet(weight: 125, reps: 10)])]),
            // Two workouts in one week: the heavier one counts.
            TestSupport.session(nil, date: TestSupport.date(2026, 11, 17), [(bench, [PerformedSet(weight: 130, reps: 10)]),
                                                                            (row, [PerformedSet(weight: 95, reps: 10)])]),
            TestSupport.session(nil, date: TestSupport.date(2026, 11, 20), [(bench, [PerformedSet(weight: 135, reps: 8),
                                                                                     PerformedSet(type: .warmup, weight: 185, reps: 2)])]),
            TestSupport.session(nil, date: TestSupport.date(2026, 11, 26), [(bench, [PerformedSet(weight: 145, reps: 10)]),
                                                                            (row, [PerformedSet(weight: 90, reps: 10)])]),
        ]
        let trends = WeeklyProgress.trends(from: sessions, stats: stats, weeks: 8, now: TestSupport.date(2026, 11, 27))
        let b = trends.first { $0.name == "Bench Press" }!
        XCTAssertEqual(b.weeks.map(\.best), [125, 135, 145], "Warm-ups ignored, best of the week used")
        XCTAssertEqual(b.change, 10)
        XCTAssertEqual(b.totalChange, 20)
        XCTAssertEqual(b.status, .heavier)
        let r = trends.first { $0.name == "Barbell Row" }!
        XCTAssertEqual(r.status, .lighter)
        XCTAssertEqual(r.change, -5)
    }

    func testSingleWeekIsNewAndOldWeeksAreDropped() {
        let bench = TestSupport.bench()
        let sessions = [
            TestSupport.session(nil, date: TestSupport.date(2026, 6, 1), [(bench, [PerformedSet(weight: 95, reps: 10)])]),
            TestSupport.session(nil, date: TestSupport.date(2026, 11, 26), [(bench, [PerformedSet(weight: 145, reps: 10)])]),
        ]
        let t = WeeklyProgress.trends(from: sessions, stats: stats, weeks: 8, now: TestSupport.date(2026, 11, 27)).first!
        XCTAssertEqual(t.weeks.count, 1)
        XCTAssertNil(t.change)
        XCTAssertEqual(t.status, .new)
    }

    func testBodyweightExercisesTrackReps() {
        let pullup = Exercise(name: "Pull-up", primary: .back, equipment: .bodyweight, kind: .bodyweight)
        let sessions = [
            TestSupport.session(nil, date: TestSupport.date(2026, 11, 18), [(pullup, [PerformedSet(weight: 0, reps: 8)])]),
            TestSupport.session(nil, date: TestSupport.date(2026, 11, 25), [(pullup, [PerformedSet(weight: 0, reps: 10)])]),
        ]
        let t = WeeklyProgress.trends(from: sessions, stats: stats, weeks: 8, now: TestSupport.date(2026, 11, 27)).first!
        XCTAssertFalse(t.usesWeight)
        XCTAssertEqual(t.change, 2)
    }
}
