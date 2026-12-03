import XCTest
import SwiftData
@testable import RepTrack

/// End-to-end tests against a real (in-memory) SwiftData store.
@MainActor
final class WorkoutIntegrationTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUp() async throws {
        container = try TestSupport.container()
        context = container.mainContext
        UserDefaults.standard.set(false, forKey: SettingsKey.autoStartRest)
        UserDefaults.standard.set(false, forKey: SettingsKey.restNotifications)
    }

    override func tearDown() async throws {
        UserDefaults.standard.removeObject(forKey: SettingsKey.autoStartRest)
        UserDefaults.standard.removeObject(forKey: SettingsKey.restNotifications)
    }

    private func timer() -> RestTimer {
        let t = RestTimer(defaults: UserDefaults(suiteName: "it-\(UUID().uuidString)")!, restore: false)
        t.notificationsEnabled = { false }
        return t
    }

    func testLibrarySeedsAllBriefExercisesOnce() {
        ExerciseLibrary.seedIfNeeded(context)
        ExerciseLibrary.seedIfNeeded(context)
        let all = try! context.fetch(FetchDescriptor<Exercise>())
        XCTAssertEqual(all.count, ExerciseLibrary.entries.count)
        for name in ["Barbell Bench Press", "Lat Pulldown", "Hammer Curl", "Skull Crushers", "Arnold Press",
                     "Bulgarian Split Squat", "Russian Twist"] {
            XCTAssertTrue(all.contains { $0.name == name }, name)
        }
    }

    func testStartingRoutinePrefillsFromPreviousWorkout() throws {
        let bench = TestSupport.bench()
        context.insert(bench)
        TestSupport.session(context, date: .now.addingTimeInterval(-7 * 86_400), [
            (bench, [PerformedSet(weight: 40, reps: 12), PerformedSet(weight: 45, reps: 10), PerformedSet(weight: 50, reps: 8)]),
        ])
        let routine = Routine(name: "Chest")
        context.insert(routine)
        let item = RoutineExercise(exercise: bench, order: 0, targetSets: 3)
        context.insert(item)
        item.routine = routine
        try context.save()

        let session = ActiveWorkoutViewModel.startWorkout(from: routine, context: context)
        let sets = session.orderedExercises.first!.orderedSets
        XCTAssertEqual(sets.map(\.weight), [40, 45, 50])
        XCTAssertEqual(sets.map(\.reps), [12, 10, 8])
        XCTAssertTrue(sets.allSatisfy { !$0.isCompleted })

        let vm = ActiveWorkoutViewModel(session: session, context: context, timer: timer())
        let we = session.orderedExercises.first!
        XCTAssertEqual(vm.previousSet(for: sets[1], in: we)?.weight, 45)
    }

    func testFinishSavesOnlyCompletedSetsAndDetectsRecord() throws {
        let bench = TestSupport.bench()
        context.insert(bench)
        TestSupport.session(context, date: .now.addingTimeInterval(-7 * 86_400), [(bench, [PerformedSet(weight: 100, reps: 10)])])
        try context.save()

        let session = ActiveWorkoutViewModel.startWorkout(from: nil, name: "Test", context: context)
        let vm = ActiveWorkoutViewModel(session: session, context: context, timer: timer())
        vm.addExercise(bench)
        let we = session.orderedExercises.first!
        let first = we.orderedSets.first!
        first.weight = 110
        vm.toggleComplete(first, in: we)
        XCTAssertNotNil(vm.celebration, "Heavier than 100 → live PR")

        vm.finish()
        XCTAssertTrue(session.isCompleted)
        XCTAssertEqual(we.orderedSets.count, 1, "Unchecked sets are dropped")
        XCTAssertTrue(vm.sessionRecords().contains { $0.kind == .heaviestWeight && $0.value == 110 })
    }

    func testActiveWorkoutPersistsAndRestores() throws {
        let bench = TestSupport.bench()
        context.insert(bench)
        let session = ActiveWorkoutViewModel.startWorkout(from: nil, context: context)
        let vm = ActiveWorkoutViewModel(session: session, context: context, timer: timer())
        vm.addExercise(bench)

        let state = AppState()
        state.restoreActiveWorkout(context)
        XCTAssertEqual(state.activeSession?.id, session.id)
        XCTAssertEqual(state.activeSession?.orderedExercises.count, 1)
    }

    func testDiscardDeletesEverything() throws {
        let bench = TestSupport.bench()
        context.insert(bench)
        let session = ActiveWorkoutViewModel.startWorkout(from: nil, context: context)
        let vm = ActiveWorkoutViewModel(session: session, context: context, timer: timer())
        vm.addExercise(bench)
        vm.discard()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SetLog>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), 1, "Library exercise survives")
    }

    func testEditingHistoryRecalculatesRecords() throws {
        let bench = TestSupport.bench()
        context.insert(bench)
        TestSupport.session(context, date: .now.addingTimeInterval(-14 * 86_400), [(bench, [PerformedSet(weight: 100, reps: 10)])])
        let later = TestSupport.session(context, date: .now.addingTimeInterval(-7 * 86_400), [(bench, [PerformedSet(weight: 110, reps: 10)])])
        try context.save()

        func records() throws -> [PersonalRecordEvent] {
            let index = HistoryIndex(sessions: try context.fetch(FetchDescriptor<WorkoutSession>()))
            return PRDetector.events(for: index.history(for: bench.id))
        }
        XCTAssertTrue(try records().contains { $0.kind == .heaviestWeight })

        later.orderedExercises.first!.orderedSets.first!.weight = 95
        try context.save()
        XCTAssertFalse(try records().contains { $0.kind == .heaviestWeight })
    }

    func testUnitConversionConvertsHistory() throws {
        let bench = TestSupport.bench()
        context.insert(bench)
        TestSupport.session(context, date: .now, [(bench, [PerformedSet(weight: 100, reps: 10)])])
        let m = BodyMeasurement()
        m.bodyWeight = 180
        m.waist = 32
        context.insert(m)
        try context.save()

        UnitConversion.convertAll(in: context, from: .lbs, to: .kg)
        XCTAssertEqual(try context.fetch(FetchDescriptor<SetLog>()).first!.weight, 45.36, accuracy: 0.01)
        XCTAssertEqual(m.bodyWeight!, 81.65, accuracy: 0.01)
        XCTAssertEqual(m.waist!, 81.28, accuracy: 0.01)
    }

    func testRepeatWorkoutCopiesCompletedSets() throws {
        let bench = TestSupport.bench()
        context.insert(bench)
        let old = TestSupport.session(context, name: "Push", date: .now.addingTimeInterval(-7 * 86_400),
                                      [(bench, [PerformedSet(weight: 100, reps: 10), PerformedSet(weight: 105, reps: 8)])])
        try context.save()
        let copy = ActiveWorkoutViewModel.repeatWorkout(old, context: context)
        XCTAssertEqual(copy.name, "Push")
        XCTAssertEqual(copy.status, .active)
        XCTAssertEqual(copy.orderedExercises.first?.orderedSets.map(\.weight), [100, 105])
        XCTAssertTrue(copy.orderedExercises.first!.orderedSets.allSatisfy { !$0.isCompleted })
    }
}
