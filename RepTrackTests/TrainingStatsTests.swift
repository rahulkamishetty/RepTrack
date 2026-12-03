import XCTest
@testable import RepTrack

@MainActor
final class TrainingStatsTests: XCTestCase {
    // 2026-11-23 is a Monday.
    private let stats = TrainingStats(firstWeekday: 2)

    func testWeekBoundariesStartMonday() {
        let wed = TestSupport.date(2026, 11, 25)
        XCTAssertEqual(stats.weekStart(wed), Calendar.current.startOfDay(for: TestSupport.date(2026, 11, 23)))
        XCTAssertEqual(stats.days(ofWeekContaining: wed).count, 7)
    }

    func testVolumeAndMuscleCounts() {
        let bench = TestSupport.bench()
        let s = TestSupport.session(nil, date: TestSupport.date(2026, 11, 24), [
            (bench, [PerformedSet(type: .warmup, weight: 45, reps: 10),
                     PerformedSet(weight: 100, reps: 10), PerformedSet(weight: 100, reps: 10)]),
        ])
        XCTAssertEqual(stats.volume(of: [s]), 2000)
        let counts = stats.muscleSetCounts([s])
        XCTAssertEqual(counts[.chest], 2)
        XCTAssertEqual(counts[.triceps], 1, "Secondary muscles count half")
        XCTAssertNil(counts[.back])
    }

    func testWeekStreak() {
        let bench = TestSupport.bench()
        let set = [PerformedSet(weight: 100, reps: 10)]
        // Two workouts in each of three consecutive weeks, then the current week in progress with one.
        var sessions: [WorkoutSession] = []
        for day in [2, 4, 9, 11, 16, 18, 23] {
            sessions.append(TestSupport.session(nil, date: TestSupport.date(2026, 11, day), [(bench, set)]))
        }
        let now = TestSupport.date(2026, 11, 24)
        let streak = stats.weekStreak(sessions, target: 2, now: now)
        XCTAssertEqual(streak.current, 3, "In-progress week doesn't break the streak")
        XCTAssertEqual(streak.longest, 3)

        sessions.append(TestSupport.session(nil, date: TestSupport.date(2026, 11, 24, hour: 7), [(bench, set)]))
        XCTAssertEqual(stats.weekStreak(sessions, target: 2, now: now).current, 4)
    }

    func testWeeklyComparisonMatchesBriefExample() {
        let bench = TestSupport.bench()
        let row = TestSupport.row()
        let lastWeek = TestSupport.session(nil, date: TestSupport.date(2026, 11, 17), [
            (bench, [PerformedSet(weight: 100, reps: 10)]),
            (row, [PerformedSet(weight: 80, reps: 12)]),
        ])
        let thisWeek = TestSupport.session(nil, date: TestSupport.date(2026, 11, 24), [
            (bench, [PerformedSet(weight: 110, reps: 10)]),
        ])
        let rows = stats.compare([lastWeek, thisWeek], weekA: TestSupport.date(2026, 11, 17), weekB: TestSupport.date(2026, 11, 24))
        let benchRow = rows.first { $0.name == "Bench Press" }!
        XCTAssertEqual(benchRow.weightChange!, 10, accuracy: 0.001)
        XCTAssertEqual(benchRow.volumeChange!, 10, accuracy: 0.001)

        let rowRow = rows.first { $0.name == "Barbell Row" }!
        XCTAssertNil(rowRow.b)
        XCTAssertNil(rowRow.weightChange, "Missing data must not produce a percentage")
    }

    func testHistoryIndexSkipsIncompleteAndActiveSessions() {
        let bench = TestSupport.bench()
        let done = TestSupport.session(nil, date: TestSupport.date(2026, 11, 17), [(bench, [PerformedSet(weight: 100, reps: 10)])])
        let active = TestSupport.session(nil, date: TestSupport.date(2026, 11, 24), [(bench, [PerformedSet(weight: 200, reps: 10)])])
        active.status = .active
        let index = HistoryIndex(sessions: [done, active])
        XCTAssertEqual(index.history(for: bench.id).count, 1)
        XCTAssertEqual(index.last(for: bench.id)?.topSet?.weight, 100)
    }
}
