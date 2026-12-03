import SwiftUI
import SwiftData

struct HistoryView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case workouts = "Workouts", exercises = "Exercises", muscles = "Muscles"
        var id: String { rawValue }
    }
    enum Grouping: String, CaseIterable, Identifiable {
        case day = "Day", week = "Week", month = "Month"
        var id: String { rawValue }
    }

    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2

    @State private var mode: Mode = .workouts
    @State private var grouping: Grouping = .week
    @State private var filter: DateRangeFilter = .all
    @State private var customStart = Calendar.current.date(byAdding: .month, value: -1, to: .now)!
    @State private var customEnd = Date.now
    @State private var muscleFilter: MuscleGroup?
    @State private var search = ""

    private var interval: DateInterval {
        DateRangePicker(filter: $filter, customStart: $customStart, customEnd: $customEnd).interval
    }

    private var filtered: [WorkoutSession] {
        sessions.filter { s in
            s.isCompleted && interval.contains(s.startedAt)
            && (muscleFilter == nil || s.orderedExercises.contains { we in
                guard let ex = we.exercise, !we.completedWorkingSets.isEmpty else { return false }
                return ex.primaryMuscle == muscleFilter || ex.secondaryMuscles.contains(muscleFilter!)
            })
            && (search.isEmpty || s.name.localizedCaseInsensitiveContains(search)
                || s.orderedExercises.contains { ($0.exercise?.name ?? $0.exerciseName).localizedCaseInsensitiveContains(search) })
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("View", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    DateRangePicker(filter: $filter, customStart: $customStart, customEnd: $customEnd)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

                switch mode {
                case .workouts: workoutsList
                case .exercises: exercisesList
                case .muscles: musclesList
                }
            }
            .searchable(text: $search, prompt: "Search workouts or exercises")
            .navigationTitle("History")
            .toolbar {
                if mode == .workouts {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Picker("Group by", selection: $grouping) {
                                ForEach(Grouping.allCases) { Text("By \($0.rawValue)").tag($0) }
                            }
                        } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
                    }
                }
            }
        }
    }

    // MARK: Workouts

    @ViewBuilder
    private var workoutsList: some View {
        let list = filtered
        if list.isEmpty {
            ContentUnavailableView("No workouts", systemImage: "calendar.badge.exclamationmark",
                                   description: Text("Completed workouts will appear here."))
        }
        if let m = muscleFilter {
            Section {
                HStack {
                    Text("Filtered: \(m.displayName)")
                    Spacer()
                    Button("Clear") { muscleFilter = nil }
                }
            }
        }
        ForEach(groups(list), id: \.0) { title, items in
            Section {
                ForEach(items) { s in
                    NavigationLink { WorkoutDetailView(session: s) } label: { WorkoutRow(session: s, unit: unit) }
                }
            } header: {
                HStack {
                    Text(title)
                    Spacer()
                    Text("\(items.count) workout\(items.count == 1 ? "" : "s") · \(Fmt.volume(TrainingStats().volume(of: items), unit))")
                }
            }
        }
    }

    private func groups(_ list: [WorkoutSession]) -> [(String, [WorkoutSession])] {
        let stats = TrainingStats(firstWeekday: firstWeekday)
        let cal = stats.calendar
        func key(_ d: Date) -> Date {
            switch grouping {
            case .day: cal.startOfDay(for: d)
            case .week: stats.weekStart(d)
            case .month: cal.dateInterval(of: .month, for: d)?.start ?? d
            }
        }
        let grouped = Dictionary(grouping: list) { key($0.startedAt) }
        return grouped.keys.sorted(by: >).map { k in
            let title: String = switch grouping {
            case .day: k.formatted(.dateTime.weekday(.wide).month(.wide).day())
            case .week: "Week of " + k.formatted(.dateTime.month(.abbreviated).day().year())
            case .month: k.formatted(.dateTime.month(.wide).year())
            }
            return (title, grouped[k]!)
        }
    }

    // MARK: Exercises

    @ViewBuilder
    private var exercisesList: some View {
        let index = HistoryIndex(sessions: sessions)
        let list = exercises.filter { ex in
            let h = index.history(for: ex.id).filter { interval.contains($0.date) }
            return !h.isEmpty && (search.isEmpty || ex.name.localizedCaseInsensitiveContains(search))
        }
        if list.isEmpty {
            ContentUnavailableView("No exercises logged", systemImage: "dumbbell")
        }
        ForEach(list) { ex in
            let h = index.history(for: ex.id)
            NavigationLink { ExerciseDetailView(exercise: ex) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ex.name).font(.headline)
                    Text("\(h.count) sessions · last \(h.last?.date.formatted(date: .abbreviated, time: .omitted) ?? "—")")
                        .font(.caption).foregroundStyle(.secondary)
                    if let last = h.last, let top = last.topSet {
                        Text("Last top set: \(Fmt.set(top, kind: ex.kind, unit: unit))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: Muscles

    @ViewBuilder
    private var musclesList: some View {
        let stats = TrainingStats(firstWeekday: firstWeekday)
        let counts = stats.muscleSetCounts(sessions.filter { $0.isCompleted && interval.contains($0.startedAt) })
        Section {
            ForEach(MuscleGroup.allCases) { m in
                Button {
                    muscleFilter = m
                    mode = .workouts
                } label: {
                    HStack {
                        Text(m.displayName).foregroundStyle(.primary)
                        Spacer()
                        Text("\(Fmt.number(counts[m] ?? 0)) sets").foregroundStyle(.secondary).monospacedDigit()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
        } footer: {
            Text("Working sets in the selected range. Tap a muscle to see the workouts that trained it.")
        }
    }
}

struct WorkoutRow: View {
    let session: WorkoutSession
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(session.name).font(.headline)
                Spacer()
                Text(session.startedAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(session.orderedExercises.filter { !$0.isSkipped }.map { $0.exercise?.name ?? $0.exerciseName }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            HStack(spacing: 12) {
                Label(Fmt.shortDuration(session.duration()), systemImage: "clock")
                Label("\(session.orderedExercises.reduce(0) { $0 + $1.completedWorkingSets.count }) sets", systemImage: "square.stack.3d.up")
                Label(Fmt.volume(TrainingStats().volume(of: [session]), unit), systemImage: "scalemass")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Detail

struct WorkoutDetailView: View {
    let session: WorkoutSession
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @Query private var allSessions: [WorkoutSession]
    @State private var editing = false
    @State private var confirmDelete = false

    var body: some View {
        let index = HistoryIndex(sessions: allSessions)
        let records = session.orderedExercises.compactMap(\.exercise?.id).flatMap { id in
            PRDetector.events(for: index.history(for: id)).filter { $0.sessionID == session.id }
        }
        List {
            Section {
                LabeledContent("Date", value: session.startedAt.formatted(date: .complete, time: .shortened))
                LabeledContent("Duration", value: Fmt.shortDuration(session.duration()))
                LabeledContent("Working sets", value: "\(session.orderedExercises.reduce(0) { $0 + $1.completedWorkingSets.count })")
                LabeledContent("Volume", value: Fmt.volume(TrainingStats().volume(of: [session]), unit))
                if !session.muscleGroups.isEmpty {
                    LabeledContent("Muscles", value: session.muscleGroups.map(\.displayName).joined(separator: ", "))
                }
            }
            if !records.isEmpty {
                Section("Personal records") {
                    ForEach(records) { pr in
                        let t = pr.describe(unit: unit)
                        Label("\(pr.exerciseName): \(pr.kind.displayName) \(t.previous) → \(t.new)", systemImage: "trophy.fill")
                            .font(.subheadline)
                            .foregroundStyle(.primary, Color.record)
                    }
                }
            }
            ForEach(session.orderedExercises.filter { !$0.isSkipped }) { we in
                Section {
                    ForEach(Array(we.orderedSets.enumerated()), id: \.element.id) { i, s in
                        HStack {
                            SetTypeBadge(type: s.type, number: i + 1)
                            Text(Fmt.set(PerformedSet(s), kind: we.kind, unit: unit)).monospacedDigit()
                            if let rpe = s.rpe { Text("RPE \(Fmt.number(rpe))").font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            if !s.isCompleted { Text("not completed").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    if !we.notes.isEmpty { Text(we.notes).font(.caption).foregroundStyle(.secondary) }
                    if let e = we.effort { Label(e.displayName, systemImage: e.symbol).font(.caption).foregroundStyle(.secondary) }
                } header: {
                    HStack {
                        Text(we.exercise?.name ?? we.exerciseName)
                        Spacer()
                        if we.kind.supportsVolumeAndOneRepMax {
                            Text(Fmt.volume(StrengthMath.volume(of: we.orderedSets.filter(\.isCompleted).map(PerformedSet.init), kind: we.kind), unit))
                        }
                    }
                }
            }
            if !session.notes.isEmpty {
                Section("Notes") { Text(session.notes) }
            }
        }
        .navigationTitle(session.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { editing = true } label: { Label("Edit", systemImage: "pencil") }
                    Button { appState.repeatWorkout(session, context: context) } label: {
                        Label("Repeat as New Workout", systemImage: "arrow.clockwise")
                    }
                    .disabled(appState.activeSession != nil)
                    Button { duplicate() } label: { Label("Duplicate Entry", systemImage: "plus.square.on.square") }
                    Divider()
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(isPresented: $editing) {
            NavigationStack { WorkoutEditView(session: session) }
        }
        .alert("Delete this workout?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                context.delete(session)
                try? context.save()
                dismiss()
            }
        } message: {
            Text("Analytics and personal records will be recalculated without it.")
        }
    }

    /// Creates an identical completed copy (e.g. to log the same session on another date, then edit it).
    private func duplicate() {
        let copy = WorkoutSession(name: session.name, routine: session.routine, startedAt: .now)
        copy.status = .completed
        copy.endedAt = Date.now.addingTimeInterval(session.duration())
        copy.notes = session.notes
        context.insert(copy)
        for old in session.orderedExercises {
            guard let ex = old.exercise else { continue }
            let we = WorkoutExercise(exercise: ex, order: old.order, repMin: old.repMin, repMax: old.repMax, restSeconds: old.restSeconds)
            we.isSkipped = old.isSkipped
            we.notes = old.notes
            we.effortRaw = old.effortRaw
            context.insert(we)
            we.session = copy
            for s in old.orderedSets {
                let n = SetLog(order: s.order, type: s.type, weight: s.weight, reps: s.reps, durationSeconds: s.durationSeconds)
                n.isCompleted = s.isCompleted
                n.rpe = s.rpe
                context.insert(n)
                n.workoutExercise = we
            }
        }
        try? context.save()
        Haptics.success()
    }
}

// MARK: - Edit past workout

struct WorkoutEditView: View {
    @Bindable var session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @State private var showPicker = false
    @State private var durationMinutes: Int = 0

    var body: some View {
        Form {
            Section("Workout") {
                TextField("Name", text: $session.name)
                DatePicker("Date", selection: $session.startedAt)
                Stepper("Duration: \(durationMinutes) min", value: $durationMinutes, in: 1...600, step: 5)
                TextField("Notes", text: $session.notes, axis: .vertical)
            }
            ForEach(session.orderedExercises) { we in
                Section {
                    ForEach(we.orderedSets) { s in
                        EditableSetRow(set: s, kind: we.kind, unit: unit)
                    }
                    .onDelete { offsets in
                        let list = we.orderedSets
                        for i in offsets { we.sets?.removeAll { $0.id == list[i].id }; context.delete(list[i]) }
                        for (i, s) in we.orderedSets.enumerated() { s.order = i }
                    }
                    Button("Add Set") {
                        let last = we.orderedSets.last
                        let s = SetLog(order: we.orderedSets.count, weight: last?.weight ?? 0, reps: last?.reps ?? 8,
                                       durationSeconds: last?.durationSeconds ?? 0)
                        s.isCompleted = true
                        context.insert(s)
                        s.workoutExercise = we
                        we.isSkipped = false
                    }
                    Button("Remove Exercise", role: .destructive) {
                        session.exercises?.removeAll { $0.id == we.id }
                        context.delete(we)
                    }
                } header: {
                    Text(we.exercise?.name ?? we.exerciseName)
                }
            }
            Section {
                Button { showPicker = true } label: { Label("Add Exercise", systemImage: "plus") }
            }
        }
        .navigationTitle("Edit Workout")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { durationMinutes = max(1, Int(session.duration() / 60)) }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    session.accumulatedPauseSeconds = 0
                    session.pausedAt = nil
                    session.endedAt = session.startedAt.addingTimeInterval(TimeInterval(durationMinutes * 60))
                    try? context.save()
                    dismiss()
                }
            }
        }
        .sheet(isPresented: $showPicker) {
            ExercisePickerView(multiSelect: true) { picked in
                var order = (session.orderedExercises.map(\.order).max() ?? -1) + 1
                for ex in picked {
                    let we = WorkoutExercise(exercise: ex, order: order)
                    context.insert(we)
                    we.session = session
                    let s = SetLog(order: 0, weight: 0, reps: 8)
                    s.isCompleted = true
                    context.insert(s)
                    s.workoutExercise = we
                    order += 1
                }
            }
        }
    }
}

struct EditableSetRow: View {
    @Bindable var set: SetLog
    let kind: ExerciseKind
    let unit: WeightUnit

    var body: some View {
        HStack {
            Menu {
                Picker("Type", selection: $set.type) {
                    ForEach(SetType.allCases) { Text($0.displayName).tag($0) }
                }
            } label: {
                SetTypeBadge(type: set.type, number: set.order + 1)
            }
            if kind == .duration {
                TextField("sec", value: $set.durationSeconds, format: .number)
                    .keyboardType(.numberPad)
                    .frame(width: 60)
                Text("s").foregroundStyle(.secondary)
            } else {
                TextField(unit.symbol, value: $set.weight, format: .number)
                    .keyboardType(.decimalPad)
                    .frame(width: 70)
                Text("\(unit.symbol) ×").foregroundStyle(.secondary)
                TextField("reps", value: $set.reps, format: .number)
                    .keyboardType(.numberPad)
                    .frame(width: 44)
            }
            Spacer()
            Toggle("Done", isOn: $set.isCompleted).labelsHidden()
        }
        .textFieldStyle(.roundedBorder)
    }
}
