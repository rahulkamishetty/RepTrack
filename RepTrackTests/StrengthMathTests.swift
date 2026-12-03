import XCTest
@testable import RepTrack

final class StrengthMathTests: XCTestCase {
    func testEpleyEstimate() {
        XCTAssertEqual(StrengthMath.estimatedOneRepMax(weight: 100, reps: 10)!, 133.333, accuracy: 0.01)
        XCTAssertEqual(StrengthMath.estimatedOneRepMax(weight: 200, reps: 1), 200)
    }

    func testEpleyRejectsMeaninglessInput() {
        XCTAssertNil(StrengthMath.estimatedOneRepMax(weight: 0, reps: 10))
        XCTAssertNil(StrengthMath.estimatedOneRepMax(weight: 100, reps: 0))
        XCTAssertNil(StrengthMath.estimatedOneRepMax(weight: 100, reps: 20), "High-rep sets are excluded")
    }

    func testVolumeExcludesWarmupsAndIncludesDropSets() {
        let sets = [
            PerformedSet(type: .warmup, weight: 45, reps: 10),
            PerformedSet(type: .working, weight: 100, reps: 10),
            PerformedSet(type: .working, weight: 100, reps: 8),
            PerformedSet(type: .drop, weight: 80, reps: 6),
        ]
        let expected: Double = 1000 + 800 + 480 // 100×10 + 100×8 + 80×6
        XCTAssertEqual(StrengthMath.volume(of: sets, kind: .weighted), expected)
    }

    func testVolumeNotAppliedToNonWeightedKinds() {
        let sets = [PerformedSet(weight: 20, reps: 10)]
        XCTAssertEqual(StrengthMath.volume(of: sets, kind: .bodyweight), 0)
        XCTAssertEqual(StrengthMath.volume(of: sets, kind: .assisted), 0)
        XCTAssertEqual(StrengthMath.volume(of: sets, kind: .duration), 0)
        XCTAssertNil(StrengthMath.bestOneRepMax(of: sets, kind: .assisted))
    }

    func testTopSetRules() {
        let sets = [PerformedSet(weight: 40, reps: 12), PerformedSet(weight: 50, reps: 8), PerformedSet(weight: 50, reps: 9)]
        XCTAssertEqual(StrengthMath.topSet(of: sets, kind: .weighted)?.reps, 9)
        XCTAssertEqual(StrengthMath.topSet(of: sets, kind: .assisted)?.weight, 40, "Least assistance wins")
        let holds = [PerformedSet(weight: 0, reps: 0, durationSeconds: 45), PerformedSet(weight: 0, reps: 0, durationSeconds: 60)]
        XCTAssertEqual(StrengthMath.topSet(of: holds, kind: .duration)?.durationSeconds, 60)
    }

    func testPercentChangeHandlesMissingBaseline() {
        XCTAssertEqual(StrengthMath.percentChange(from: 100, to: 110)!, 10, accuracy: 0.0001)
        XCTAssertEqual(StrengthMath.percentChange(from: 80, to: 90)!, 12.5, accuracy: 0.0001)
        XCTAssertNil(StrengthMath.percentChange(from: 0, to: 50), "No misleading +∞%")
        XCTAssertNil(StrengthMath.percentChange(from: nil, to: 50))
        XCTAssertNil(StrengthMath.percentChange(from: 50, to: nil))
    }

    func testFormatting() {
        XCTAssertEqual(Fmt.set(PerformedSet(weight: 40, reps: 12), kind: .weighted, unit: .lbs), "40 lbs × 12")
        XCTAssertEqual(Fmt.set(PerformedSet(weight: 0, reps: 10), kind: .bodyweight, unit: .lbs), "BW × 10")
        XCTAssertEqual(Fmt.seconds(90), "1:30")
        XCTAssertEqual(Fmt.seconds(45), "45s")
        XCTAssertEqual(Fmt.number(47.5), "47.5")
    }

    func testUnitFactors() {
        XCTAssertEqual(WeightUnit.lbs.weightFactor(to: .kg) * WeightUnit.kg.weightFactor(to: .lbs), 1, accuracy: 1e-12)
        XCTAssertEqual(100 * WeightUnit.lbs.weightFactor(to: .kg), 45.359237, accuracy: 1e-9)
        XCTAssertEqual(10 * WeightUnit.lbs.lengthFactor(to: .kg), 25.4, accuracy: 1e-9)
    }
}
