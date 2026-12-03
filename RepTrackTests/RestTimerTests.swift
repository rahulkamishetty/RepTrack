import XCTest
@testable import RepTrack

@MainActor
final class RestTimerTests: XCTestCase {
    private var clock = Date(timeIntervalSince1970: 1_000_000)
    private var defaults: UserDefaults!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "RestTimerTests-\(UUID().uuidString)")
    }

    private func makeTimer() -> RestTimer {
        let t = RestTimer(defaults: defaults, restore: false)
        t.now = { [unowned self] in self.clock }
        t.notificationsEnabled = { false }
        return t
    }

    func testCountsDownFromTimestampNotTicks() {
        let t = makeTimer()
        t.start(seconds: 90)
        clock += 30 // e.g. app was in the background with no ticks at all
        XCTAssertEqual(t.remaining(), 60, accuracy: 0.001)
    }

    func testPauseFreezesAndResumeContinues() {
        let t = makeTimer()
        t.start(seconds: 60)
        clock += 20
        t.pause()
        clock += 100
        XCTAssertEqual(t.remaining(), 40, accuracy: 0.001)
        t.resume()
        clock += 10
        XCTAssertEqual(t.remaining(), 30, accuracy: 0.001)
    }

    func testExtendAndSkip() {
        let t = makeTimer()
        t.start(seconds: 60)
        t.extend(by: 15)
        XCTAssertEqual(t.remaining(), 75, accuracy: 0.001)
        t.skip()
        XCTAssertFalse(t.isActive)
    }

    func testCompletionDetected() {
        let t = makeTimer()
        t.start(seconds: 30)
        clock += 31
        t.checkCompletion()
        XCTAssertEqual(t.finishedCount, 1)
        XCTAssertFalse(t.isActive)
    }

    func testRestoresAfterRelaunch() {
        let t = makeTimer()
        t.start(seconds: 120)
        let relaunched = RestTimer(defaults: defaults, restore: false)
        relaunched.now = { [unowned self] in self.clock }
        relaunched.notificationsEnabled = { false }
        XCTAssertFalse(relaunched.isActive)

        // Restore against the real clock: an end date in the future is picked up.
        defaults.set(Date.now.addingTimeInterval(50).timeIntervalSince1970, forKey: "rest.end")
        let restored = RestTimer(defaults: defaults, restore: true)
        XCTAssertTrue(restored.isActive)
        XCTAssertEqual(restored.remaining(), 50, accuracy: 1)
        restored.skip()
    }
}
