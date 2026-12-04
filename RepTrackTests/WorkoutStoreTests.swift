import XCTest
import SwiftData
@testable import RepTrack

@MainActor
final class WorkoutStoreTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    /// Thursday 3 Dec 2026.
    private let thursday = TestSupport.date(2026, 12, 3, hour: 9)

    override func setUp() async throws {
        container = try TestSupport.container()
        ExerciseLibrary.seedIfNeeded(context)
        // seedIfNeeded only builds the starter plan once per install; make sure this store has it.
        if try context.fetchCount(FetchDescriptor<Routine>()) == 0 { ExerciseLibrary.seedStarterPlan(context) }
        try context.save()
    }

    private func routine(_ name: String) throws -> Routine {
        try XCTUnwrap(try context.fetch(FetchDescriptor<Routine>()).first { $0.name == name })
    }

    private var schedule: [ScheduleEntry] { (try? context.fetch(FetchDescriptor<ScheduleEntry>())) ?? [] }

    func testStarterPlanHasEveryExercise() throws {
        let names = ["Chest", "Back", "Legs", "Shoulders", "Arms"]
        for n in names {
            let r = try routine(n)
            XCTAssertGreaterThanOrEqual(r.orderedExercises.compactMap(\.exercise).count, 4, "\(n) is missing exercises")
        }
        XCTAssertEqual(schedule.count, 7)
        XCTAssertEqual(WorkoutStore.scheduledRoutine(on: thursday, schedule: schedule)?.name, "Shoulders")
        XCTAssertNil(WorkoutStore.scheduledRoutine(on: TestSupport.date(2026, 12, 6), schedule: schedule), "Sunday is rest")
    }

    func testTodayShowsPlanBeforeAnythingIsLogged() throws {
        let r = try routine("Shoulders")
        let items = WorkoutStore.items(session: nil, routine: r, history: HistoryIndex(performances: []), now: thursday)
        XCTAssertEqual(items.map(\.exercise.name), r.orderedExercises.compactMap { $0.exercise?.name })
        XCTAssertTrue(items.allSatisfy { $0.sets.isEmpty })
    }

    func testLoggingASetCreatesTodaysWorkoutOnce() throws {
        let r = try routine("Shoulders")
        let press = try XCTUnwrap(r.orderedExercises.first?.exercise)
        let we = WorkoutStore.workoutExercise(for: press, routine: r, context: context, now: thursday)
        WorkoutStore.addSet(to: we, weight: 95, reps: 10, context: context)
        let we2 = WorkoutStore.workoutExercise(for: press, routine: r, context: context, now: thursday.addingTimeInterval(600))
        WorkoutStore.addSet(to: we2, weight: 100, reps: 8, context: context)

        let sessions = WorkoutStore.allSessions(context)
        XCTAssertEqual(sessions.count, 1)
        let s = try XCTUnwrap(WorkoutStore.session(on: thursday, in: sessions))
        XCTAssertTrue(s.isCompleted, "Logged sets count right away for progress")
        XCTAssertEqual(s.orderedExercises.count, r.orderedExercises.count, "Whole plan is copied in")
        XCTAssertEqual(we.id, we2.id)
        XCTAssertEqual(we.orderedSets.map(\.weight), [95, 100])
        XCTAssertEqual(we.orderedSets.map(\.order), [0, 1])
    }

    func testEditAndDeleteSet() throws {
        let r = try routine("Shoulders")
        let ex = try XCTUnwrap(r.orderedExercises.first?.exercise)
        let we = WorkoutStore.workoutExercise(for: ex, routine: r, context: context, now: thursday)
        let a = WorkoutStore.addSet(to: we, weight: 95, reps: 10, context: context)
        WorkoutStore.addSet(to: we, weight: 100, reps: 8, context: context)
        WorkoutStore.update(a, weight: 97.5, reps: 9, context: context)
        XCTAssertEqual(we.orderedSets.first?.weight, 97.5)
        WorkoutStore.delete(a, context: context)
        XCTAssertEqual(we.orderedSets.map(\.weight), [100])
        XCTAssertEqual(we.orderedSets.first?.order, 0)
    }

    func testSwitchDayKeepsLoggedExercisesAndLoadsNewPlan() throws {
        let shoulders = try routine("Shoulders"), chest = try routine("Chest")
        let s = WorkoutStore.ensureTodaySession(routine: shoulders, context: context, now: thursday)
        let press = try XCTUnwrap(shoulders.orderedExercises.first?.exercise)
        let we = WorkoutStore.workoutExercise(for: press, routine: shoulders, context: context, now: thursday)
        WorkoutStore.addSet(to: we, weight: 95, reps: 10, context: context)

        WorkoutStore.switchDay(s, to: chest, context: context)

        XCTAssertEqual(s.routine?.name, "Chest")
        XCTAssertEqual(s.name, "Chest")
        let names = s.orderedExercises.compactMap { $0.exercise?.name }
        let chestNames = chest.orderedExercises.compactMap { $0.exercise?.name }
        XCTAssertEqual(Array(names.prefix(chestNames.count)), chestNames, "Chest plan first, in order")
        XCTAssertEqual(names.last, press.name, "Already-logged exercise is kept")
        XCTAssertEqual(names.count, chestNames.count + 1)
        XCTAssertEqual(s.orderedExercises.map(\.order), Array(0..<names.count))
        // The plan itself is untouched.
        XCTAssertEqual(WorkoutStore.scheduledRoutine(on: thursday, schedule: schedule)?.name, "Shoulders")
    }

    func testEditTodayOnlyThenSaveForEveryWeekday() throws {
        let chest = try routine("Chest")
        let s = WorkoutStore.ensureTodaySession(routine: chest, context: context, now: thursday)
        let originalPlan = chest.orderedExercises.compactMap { $0.exercise?.name }

        // Remove one, add one, move the new one to the top.
        WorkoutStore.removeExercise(try XCTUnwrap(s.orderedExercises.last), context: context)
        let dips = WorkoutStore.exercise(named: "Weighted Dips", context: context, guess: .chest)
        XCTAssertTrue(dips.isCustom)
        WorkoutStore.addExercise(dips, to: s, context: context)
        WorkoutStore.moveExercises(in: s, from: IndexSet(integer: s.orderedExercises.count - 1), to: 0, context: context)
        let today = s.orderedExercises.compactMap { $0.exercise?.name }
        XCTAssertEqual(today.first, "Weighted Dips")
        XCTAssertEqual(chest.orderedExercises.compactMap { $0.exercise?.name }, originalPlan, "Today-only edits leave the plan alone")

        WorkoutStore.saveAsUsual(s, context: context)

        XCTAssertEqual(chest.orderedExercises.compactMap { $0.exercise?.name }, today)
        XCTAssertEqual(WorkoutStore.scheduledRoutine(on: thursday, schedule: schedule)?.id, chest.id, "Thursday is now Chest")
        XCTAssertEqual(schedule.count, 7, "No duplicate schedule rows")
    }

    func testExerciseLookupIsCaseInsensitive() {
        let a = WorkoutStore.exercise(named: "  lat pulldown ", context: context)
        XCTAssertEqual(a.name, "Lat Pulldown")
        XCTAssertFalse(a.isCustom)
    }

    func testCustomDayAndRoutineEditing() throws {
        let push = WorkoutStore.createRoutine(named: "Push", context: context)
        let bench = WorkoutStore.exercise(named: "Barbell Bench Press", context: context)
        let fly = WorkoutStore.exercise(named: "Cable Fly", context: context)
        WorkoutStore.addExercise(bench, to: push, context: context)
        WorkoutStore.addExercise(fly, to: push, context: context)
        WorkoutStore.addExercise(bench, to: push, context: context)
        XCTAssertEqual(push.orderedExercises.count, 2, "No duplicates")
        WorkoutStore.moveExercises(in: push, from: IndexSet(integer: 1), to: 0, context: context)
        XCTAssertEqual(push.orderedExercises.first?.exercise?.name, "Cable Fly")
        WorkoutStore.setSchedule(weekday: 1, to: push, context: context)
        XCTAssertEqual(schedule.first { $0.weekday == 1 }?.routine?.name, "Push")

        // Deleting a day keeps logged workouts.
        let s = WorkoutStore.ensureTodaySession(routine: push, context: context, now: thursday)
        WorkoutStore.addSet(to: try XCTUnwrap(s.orderedExercises.first), weight: 40, reps: 12, context: context)
        WorkoutStore.deleteRoutine(push, context: context)
        XCTAssertNil(schedule.first { $0.weekday == 1 }?.routine)
        let kept = try XCTUnwrap(WorkoutStore.session(on: thursday, in: WorkoutStore.allSessions(context)))
        XCTAssertEqual(kept.orderedExercises.first?.orderedSets.first?.weight, 40)
    }

    func testLegacyUnfinishedWorkoutIsClosedKeepingDoneSets() throws {
        let bench = WorkoutStore.exercise(named: "Barbell Bench Press", context: context)
        let s = TestSupport.session(context, date: thursday, [(bench, [PerformedSet(weight: 135, reps: 10), PerformedSet(weight: 135, reps: 8)])])
        s.status = .active
        s.endedAt = nil
        s.orderedExercises.first?.orderedSets.last?.isCompleted = false
        try context.save()

        WorkoutStore.cleanUpLegacy(context)

        XCTAssertTrue(s.isCompleted)
        XCTAssertEqual(s.orderedExercises.first?.orderedSets.map(\.weight), [135])
    }

    func testLastTimeComesFromBeforeToday() throws {
        let bench = WorkoutStore.exercise(named: "Barbell Bench Press", context: context)
        TestSupport.session(context, date: TestSupport.date(2026, 11, 26), [(bench, [PerformedSet(weight: 135, reps: 10)])])
        TestSupport.session(context, date: thursday, [(bench, [PerformedSet(weight: 145, reps: 10)])])
        try context.save()
        let history = HistoryIndex(sessions: WorkoutStore.allSessions(context))
        XCTAssertEqual(WorkoutStore.lastTime(bench, history: history, now: thursday)?.topSet?.weight, 135)
        XCTAssertEqual(WorkoutStore.plannedSets(bench, routine: nil, history: history, now: thursday), 3)
    }

    // MARK: - Day muscles

    func testDayMusclesAreUserChosen() throws {
        let push = WorkoutStore.createRoutine(named: "Push", context: context)
        XCTAssertEqual(push.muscleGroups, [], "a new empty day trains nothing yet")
        WorkoutStore.setMuscles([.triceps, .chest, .shoulders], for: push, context: context)
        XCTAssertEqual(push.muscleGroups, [.chest, .shoulders, .triceps], "kept in body order")
        // Adding an exercise for another muscle doesn't change what the user picked.
        WorkoutStore.addExercise(WorkoutStore.exercise(named: "Lat Pulldown", context: context), to: push, context: context)
        XCTAssertEqual(push.muscleGroups, [.chest, .shoulders, .triceps])
    }

    func testDayWithoutChosenMusclesUsesItsExercises() throws {
        let r = WorkoutStore.createRoutine(named: "Mixed", context: context)
        WorkoutStore.addExercise(WorkoutStore.exercise(named: "Rope Pushdown", context: context), to: r, context: context)
        WorkoutStore.addExercise(WorkoutStore.exercise(named: "Barbell Bench Press", context: context), to: r, context: context)
        XCTAssertEqual(r.muscleGroups, [.chest, .triceps])
    }

    func testStarterDaysHaveMuscles() throws {
        XCTAssertEqual(try routine("Arms").targetMuscles, [.biceps, .triceps])
        XCTAssertEqual(try routine("Chest").targetMuscles, [.chest])
    }

    // MARK: - Exercise list

    private var visibleExercises: [Exercise] {
        ((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).filter { !$0.isArchived }
    }

    func testAddCustomExercise() throws {
        let ex = try XCTUnwrap(WorkoutStore.saveExercise(nil, name: "  Landmine Press ", primary: .shoulders,
                                                         equipment: .barbell, kind: .weighted, context: context))
        XCTAssertEqual(ex.name, "Landmine Press")
        XCTAssertEqual(ex.primaryMuscle, .shoulders)
        XCTAssertTrue(ex.isCustom)
        XCTAssertNil(WorkoutStore.saveExercise(nil, name: "landmine press", primary: .chest, equipment: .other,
                                               kind: .weighted, context: context), "no duplicate names")
    }

    func testRenamedBuiltInIsNotAddedBack() throws {
        let bench = try XCTUnwrap(visibleExercises.first { $0.name == "Barbell Bench Press" })
        WorkoutStore.saveExercise(bench, name: "Flat Bench", primary: .chest, equipment: .barbell, kind: .weighted, context: context)
        ExerciseLibrary.seedIfNeeded(context)
        XCTAssertFalse(visibleExercises.contains { $0.name == "Barbell Bench Press" })
        XCTAssertEqual(visibleExercises.filter { $0.name == "Flat Bench" }.count, 1)
    }

    func testDeletedExerciseLeavesDaysButKeepsHistory() throws {
        let chest = try routine("Chest")
        let fly = try XCTUnwrap(visibleExercises.first { $0.name == "Cable Fly" })
        TestSupport.session(context, date: thursday, [(fly, [PerformedSet(weight: 30, reps: 12)])])
        WorkoutStore.deleteExercise(fly, context: context)
        ExerciseLibrary.seedIfNeeded(context)

        XCTAssertFalse(visibleExercises.contains { $0.name == "Cable Fly" }, "deleted built-ins stay deleted")
        XCTAssertFalse(chest.orderedExercises.contains { $0.exercise?.id == fly.id })
        XCTAssertEqual(fly.workoutEntries?.count, 1, "logged workout still has it")

        // Adding it again brings back the same exercise, history and all.
        let back = WorkoutStore.saveExercise(nil, name: "Cable Fly", primary: .chest, equipment: .cable, kind: .weighted, context: context)
        XCTAssertEqual(back?.id, fly.id)
        XCTAssertFalse(fly.isArchived)
    }
}

