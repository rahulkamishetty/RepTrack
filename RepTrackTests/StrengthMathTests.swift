import XCTest
@testable import RepTrack

@MainActor
final class StrengthMathTests: XCTestCase {
    func testTopSetIgnoresWarmupsAndBreaksTiesByReps() {
        let sets = [PerformedSet(type: .warmup, weight: 200, reps: 5),
                    PerformedSet(weight: 145, reps: 8), PerformedSet(weight: 145, reps: 10), PerformedSet(weight: 135, reps: 12)]
        XCTAssertEqual(StrengthMath.topSet(of: sets), PerformedSet(weight: 145, reps: 10))
        XCTAssertNil(StrengthMath.topSet(of: [PerformedSet(type: .warmup, weight: 45, reps: 10)]))
    }

    func testPercentChangeHandlesMissingBaseline() {
        XCTAssertEqual(StrengthMath.percentChange(from: 100, to: 110)!, 10, accuracy: 0.0001)
        XCTAssertNil(StrengthMath.percentChange(from: 0, to: 50))
        XCTAssertNil(StrengthMath.percentChange(from: nil, to: 50))
    }

    func testFormatting() {
        XCTAssertEqual(Fmt.set(PerformedSet(weight: 40, reps: 12), unit: .lbs), "40 lbs × 12")
        XCTAssertEqual(Fmt.set(PerformedSet(weight: 0, reps: 10), unit: .lbs), "BW × 10")
        XCTAssertEqual(Fmt.load(0), "BW")
        XCTAssertEqual(Fmt.load(47.5), "47.5")
        XCTAssertEqual(Fmt.seconds(90), "1:30")
        XCTAssertEqual(Fmt.seconds(45), "45s")
    }

    func testUnitFactors() {
        XCTAssertEqual(WeightUnit.lbs.weightFactor(to: .kg) * WeightUnit.kg.weightFactor(to: .lbs), 1, accuracy: 1e-12)
        XCTAssertEqual(100 * WeightUnit.lbs.weightFactor(to: .kg), 45.359237, accuracy: 1e-9)
    }

    func testHistoryIndexSkipsUnfinishedSessions() {
        let bench = TestSupport.bench()
        let done = TestSupport.session(nil, date: TestSupport.date(2026, 11, 17), [(bench, [PerformedSet(weight: 100, reps: 10)])])
        let active = TestSupport.session(nil, date: TestSupport.date(2026, 11, 24), [(bench, [PerformedSet(weight: 200, reps: 10)])])
        active.status = .active
        let index = HistoryIndex(sessions: [done, active])
        XCTAssertEqual(index.history(for: bench.id).count, 1)
        XCTAssertEqual(index.last(for: bench.id)?.topSet?.weight, 100)
    }

    func testDayThemes() {
        XCTAssertEqual(DayTheme.for("Chest").symbol, "flame.fill")
        XCTAssertEqual(DayTheme.for("Back day").word, "BACK")
        XCTAssertEqual(DayTheme.for(nil), DayTheme.rest)
        XCTAssertEqual(DayTheme.for("Zumba"), DayTheme.for("Zumba"), "Custom names get a stable theme")
        XCTAssertEqual(TodayView.dayTitle("Chest"), "Chest Day")
        XCTAssertEqual(TodayView.dayTitle("Leg day"), "Leg day")
    }
}
