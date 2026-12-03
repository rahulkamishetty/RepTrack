import Foundation
import Observation

/// Timestamp-based rest timer: stores the end date rather than counting ticks, so it stays
/// correct while the app is backgrounded, suspended or relaunched.
@MainActor
@Observable
final class RestTimer {
    private(set) var endDate: Date?
    private(set) var pausedRemaining: TimeInterval?
    private(set) var totalDuration: TimeInterval = 0
    private(set) var exerciseName: String?
    /// Bumped each time a countdown reaches zero (views can react with `.onChange`).
    private(set) var finishedCount = 0

    @ObservationIgnored var now: () -> Date = { .now }
    @ObservationIgnored var notificationsEnabled: () -> Bool = {
        UserDefaults.standard.object(forKey: SettingsKey.restNotifications) as? Bool ?? true
    }
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults

    static let presets = [30, 60, 90, 120, 180]

    init(defaults: UserDefaults = .standard, restore: Bool = true) {
        self.defaults = defaults
        if restore { self.restore() }
    }

    var isActive: Bool { endDate != nil || pausedRemaining != nil }
    var isPaused: Bool { pausedRemaining != nil }

    func remaining(at date: Date? = nil) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        guard let endDate else { return 0 }
        return max(0, endDate.timeIntervalSince(date ?? now()))
    }

    var progress: Double {
        guard totalDuration > 0 else { return 0 }
        return 1 - remaining() / totalDuration
    }

    func start(seconds: Int, exerciseName: String? = nil) {
        totalDuration = TimeInterval(seconds)
        self.exerciseName = exerciseName
        pausedRemaining = nil
        endDate = now().addingTimeInterval(TimeInterval(seconds))
        didChange()
    }

    func pause() {
        guard let endDate else { return }
        pausedRemaining = max(0, endDate.timeIntervalSince(now()))
        self.endDate = nil
        didChange()
    }

    func resume() {
        guard let pausedRemaining else { return }
        endDate = now().addingTimeInterval(pausedRemaining)
        self.pausedRemaining = nil
        didChange()
    }

    func extend(by seconds: Int) {
        if let p = pausedRemaining {
            pausedRemaining = max(0, p + TimeInterval(seconds))
        } else if let e = endDate {
            endDate = e.addingTimeInterval(TimeInterval(seconds))
        } else {
            return
        }
        totalDuration = max(totalDuration + TimeInterval(seconds), remaining())
        didChange()
    }

    func skip() {
        endDate = nil
        pausedRemaining = nil
        didChange()
    }

    /// Called by the ticker (and directly in tests) to detect completion.
    func checkCompletion() {
        guard let endDate, now() >= endDate else { return }
        self.endDate = nil
        finishedCount += 1
        didChange(notify: false)
        Haptics.success()
    }

    // MARK: - Internals

    private func didChange(notify: Bool = true) {
        persist()
        Notifications.cancelRest()
        if notify, let endDate, notificationsEnabled() {
            Notifications.scheduleRestFinished(at: endDate, exerciseName: exerciseName)
        }
        if endDate != nil { startTicker() } else { ticker?.cancel(); ticker = nil }
    }

    private func startTicker() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self else { return }
                self.checkCompletion()
                if self.endDate == nil { self.ticker = nil; return }
            }
        }
    }

    private enum Key {
        static let end = "rest.end", paused = "rest.paused", total = "rest.total", name = "rest.name"
    }

    private func persist() {
        defaults.set(endDate?.timeIntervalSince1970, forKey: Key.end)
        defaults.set(pausedRemaining, forKey: Key.paused)
        defaults.set(totalDuration, forKey: Key.total)
        defaults.set(exerciseName, forKey: Key.name)
    }

    private func restore() {
        totalDuration = defaults.double(forKey: Key.total)
        exerciseName = defaults.string(forKey: Key.name)
        if let p = defaults.object(forKey: Key.paused) as? Double {
            pausedRemaining = p
        } else if let e = defaults.object(forKey: Key.end) as? Double {
            let end = Date(timeIntervalSince1970: e)
            if end > now() { endDate = end; startTicker() }
        }
    }
}
