import Foundation
import SwiftData
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Haptics

@MainActor
enum Haptics {
    static func tap() { impact(.light) }
    static func setCompleted() { impact(.medium) }

    static func success() {
        guard AppSettings.hapticsEnabled else { return }
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    static func warning() {
        guard AppSettings.hapticsEnabled else { return }
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
    }

    #if canImport(UIKit)
    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard AppSettings.hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
    #else
    private enum Style { case light, medium }
    private static func impact(_ style: Style) {}
    #endif
}

// MARK: - Local notifications

enum Notifications {
    static let restIdentifier = "reptrack.rest.finished"

    /// UNUserNotificationCenter traps outside an app bundle (e.g. command-line test runners).
    static var isAvailable: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    static func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func scheduleRestFinished(at date: Date, exerciseName: String?) {
        let interval = date.timeIntervalSinceNow
        guard isAvailable, interval > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Rest complete"
        content.body = exerciseName.map { "Time for your next set of \($0)." } ?? "Time for your next set."
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: restIdentifier, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    static func cancelRest() {
        guard isAvailable else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [restIdentifier])
    }
}

// MARK: - Unit conversion

enum UnitConversion {
    /// Converts every stored weight and length from one unit system to another.
    @MainActor
    static func convertAll(in context: ModelContext, from old: WeightUnit, to new: WeightUnit) {
        guard old != new else { return }
        let w = old.weightFactor(to: new), l = old.lengthFactor(to: new)
        func round(_ v: Double) -> Double { (v * 100).rounded() / 100 }

        for s in (try? context.fetch(FetchDescriptor<SetLog>())) ?? [] { s.weight = round(s.weight * w) }
        for r in (try? context.fetch(FetchDescriptor<RoutineExercise>())) ?? [] { r.targetWeight = round(r.targetWeight * w) }
        for e in (try? context.fetch(FetchDescriptor<Exercise>())) ?? [] {
            e.incrementOverride = e.incrementOverride.map { round($0 * w) }
        }
        for m in (try? context.fetch(FetchDescriptor<BodyMeasurement>())) ?? [] {
            m.bodyWeight = m.bodyWeight.map { round($0 * w) }
            m.chest = m.chest.map { round($0 * l) }
            m.arm = m.arm.map { round($0 * l) }
            m.waist = m.waist.map { round($0 * l) }
            m.leg = m.leg.map { round($0 * l) }
        }
        let d = UserDefaults.standard
        if d.double(forKey: "targetBodyWeight") > 0 {
            d.set(round(d.double(forKey: "targetBodyWeight") * w), forKey: "targetBodyWeight")
        }
        for eq in Equipment.allCases { d.removeObject(forKey: SettingsKey.increment(eq)) }
        try? context.save()
    }
}

// MARK: - Persistence

enum Persistence {
    /// Uses CloudKit only when the user enabled sync *and* the app was built with the iCloud
    /// capability; otherwise everything stays on device.
    @MainActor
    static func makeContainer(inMemory: Bool = false) -> ModelContainer {
        let schema = Schema(RepTrackSchema.models)
        let wantsSync = UserDefaults.standard.bool(forKey: SettingsKey.iCloudSync)
        let config = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: (wantsSync && !inMemory) ? .automatic : .none)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // If CloudKit isn't configured for this build, fall back to a local store
            // rather than refusing to launch.
            let local = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
            do {
                return try ModelContainer(for: schema, configurations: [local])
            } catch {
                fatalError("Could not open the RepTrack database: \(error)")
            }
        }
    }
}
