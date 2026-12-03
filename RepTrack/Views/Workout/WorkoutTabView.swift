import SwiftUI
import SwiftData

struct WorkoutTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context
    @Query(sort: \Routine.sortOrder) private var routines: [Routine]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var exercises: [Exercise]

    @State private var editing: Routine?
    @State private var showTemplates = false
    @State private var routineToDelete: Routine?

    private var lastCompleted: WorkoutSession? { sessions.first(where: \.isCompleted) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { appState.start(routine: nil, context: context) } label: {
                        Label("Start Empty Workout", systemImage: "plus.circle.fill")
                    }
                    if let last = lastCompleted {
                        Button { appState.repeatWorkout(last, context: context) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Label("Repeat Last Workout", systemImage: "arrow.clockwise.circle.fill")
                                Text("\(last.name) · \(last.startedAt.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption).foregroundStyle(.secondary).padding(.leading, 36)
                            }
                        }
                    }
                } header: {
                    Text("Quick start")
                }

                Section {
                    if routines.isEmpty {
                        ContentUnavailableView("No routines yet", systemImage: "list.bullet.rectangle",
                                               description: Text("Create a routine or start from a split template."))
                    }
                    ForEach(routines) { routine in
                        RoutineRow(routine: routine) {
                            appState.start(routine: routine, context: context)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { editing = routine }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { routineToDelete = routine } label: { Label("Delete", systemImage: "trash") }
                            Button { duplicate(routine) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                                .tint(.indigo)
                        }
                        .contextMenu {
                            Button { appState.start(routine: routine, context: context) } label: { Label("Start", systemImage: "play") }
                            Button { editing = routine } label: { Label("Edit", systemImage: "pencil") }
                            Button { duplicate(routine) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                            Button(role: .destructive) { routineToDelete = routine } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                    .onMove(perform: move)
                } header: {
                    Text("My routines")
                } footer: {
                    Text("Tap a routine to edit it. Press and hold for more options, or use Edit to reorder.")
                }
            }
            .navigationTitle("Workout")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { createRoutine() } label: { Label("New Routine", systemImage: "plus") }
                        Button { showTemplates = true } label: { Label("From Split Template", systemImage: "square.grid.2x2") }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $editing) { routine in
                NavigationStack { RoutineEditorView(routine: routine) }
            }
            .confirmationDialog("Add a split", isPresented: $showTemplates, titleVisibility: .visible) {
                ForEach(SplitTemplate.allCases) { t in
                    Button(t.rawValue) {
                        SplitTemplate.build(t, exercises: exercises, unit: AppSettings.unit,
                                            startingOrder: (routines.map(\.sortOrder).max() ?? -1) + 1, in: context)
                        try? context.save()
                    }
                }
            } message: {
                Text("Creates editable routines for the split. Assign them to days in Profile → Weekly Schedule.")
            }
            .alert("Delete \(routineToDelete?.name ?? "routine")?", isPresented: .init(
                get: { routineToDelete != nil }, set: { if !$0 { routineToDelete = nil } })) {
                Button("Delete", role: .destructive) {
                    if let r = routineToDelete { context.delete(r); try? context.save() }
                    routineToDelete = nil
                }
            } message: {
                Text("Past workouts logged from this routine are kept.")
            }
        }
    }

    private func createRoutine() {
        let r = Routine(name: "New Routine", sortOrder: (routines.map(\.sortOrder).max() ?? -1) + 1)
        context.insert(r)
        try? context.save()
        editing = r
    }

    private func duplicate(_ routine: Routine) {
        let copy = Routine(name: routine.name + " Copy", splitName: routine.splitName, sortOrder: routine.sortOrder + 1)
        copy.notes = routine.notes
        for r in routines where r.sortOrder > routine.sortOrder { r.sortOrder += 1 }
        context.insert(copy)
        for item in routine.orderedExercises {
            guard let ex = item.exercise else { continue }
            let re = RoutineExercise(exercise: ex, order: item.order, targetSets: item.targetSets, repMin: item.repMin,
                                     repMax: item.repMax, targetWeight: item.targetWeight, restSeconds: item.restSeconds)
            re.notes = item.notes
            re.targetDurationSeconds = item.targetDurationSeconds
            context.insert(re)
            re.routine = copy
        }
        try? context.save()
        Haptics.tap()
    }

    private func move(from source: IndexSet, to destination: Int) {
        var list = routines
        list.move(fromOffsets: source, toOffset: destination)
        for (i, r) in list.enumerated() { r.sortOrder = i }
        try? context.save()
    }
}

struct RoutineRow: View {
    let routine: Routine
    var onStart: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(routine.name).font(.headline)
                Text("\(routine.orderedExercises.count) exercises · \(routine.splitName)")
                    .font(.caption).foregroundStyle(.secondary)
                if !routine.muscleGroups.isEmpty {
                    Text(routine.muscleGroups.map(\.displayName).joined(separator: " · "))
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Button(action: onStart) {
                Image(systemName: "play.circle.fill").font(.title)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Start \(routine.name)")
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Routine editor

struct RoutineEditorView: View {
    @Bindable var routine: Routine
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @State private var showPicker = false

    var body: some View {
        Form {
            Section("Routine") {
                TextField("Name", text: $routine.name)
                TextField("Split (e.g. Push, Pull, Legs)", text: $routine.splitName)
                TextField("Notes", text: $routine.notes, axis: .vertical)
            }

            Section {
                ForEach(routine.orderedExercises) { item in
                    RoutineExerciseEditor(item: item, unit: unit)
                }
                .onDelete { offsets in
                    let list = routine.orderedExercises
                    for i in offsets {
                        routine.exercises?.removeAll { $0.id == list[i].id }
                        context.delete(list[i])
                    }
                    renumber()
                }
                .onMove { source, dest in
                    var list = routine.orderedExercises
                    list.move(fromOffsets: source, toOffset: dest)
                    for (i, e) in list.enumerated() { e.order = i }
                    try? context.save()
                }
                Button { showPicker = true } label: { Label("Add Exercises", systemImage: "plus.circle.fill") }
            } header: {
                Text("Exercises")
            } footer: {
                Text("Target weight 0 means “use my last performance”. Swipe to remove; use Edit to reorder.")
            }
        }
        .navigationTitle(routine.name.isEmpty ? "Routine" : routine.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { EditButton() }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { try? context.save(); dismiss() }
            }
        }
        .sheet(isPresented: $showPicker) {
            ExercisePickerView(multiSelect: true) { picked in
                var next = (routine.orderedExercises.map(\.order).max() ?? -1) + 1
                for ex in picked {
                    let re = RoutineExercise(exercise: ex, order: next,
                                             restSeconds: UserDefaults.standard.integer(forKey: SettingsKey.defaultRest).nonZero ?? 90)
                    if ex.kind == .duration { re.repMin = 30; re.repMax = 60; re.targetDurationSeconds = 30 }
                    context.insert(re)
                    re.routine = routine
                    next += 1
                }
                try? context.save()
            }
        }
    }

    private func renumber() {
        for (i, e) in routine.orderedExercises.enumerated() { e.order = i }
        try? context.save()
    }
}

struct RoutineExerciseEditor: View {
    @Bindable var item: RoutineExercise
    let unit: WeightUnit
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            Stepper("Sets: \(item.targetSets)", value: $item.targetSets, in: 1...12)
            if item.exercise?.kind == .duration {
                Stepper("Hold: \(Fmt.seconds(item.targetDurationSeconds))", value: $item.targetDurationSeconds, in: 5...600, step: 5)
            } else {
                Stepper("Min reps: \(item.repMin)", value: $item.repMin, in: 1...item.repMax)
                Stepper("Max reps: \(item.repMax)", value: $item.repMax, in: item.repMin...50)
            }
            if item.exercise?.kind != .duration {
                HStack {
                    Text(item.exercise?.kind == .assisted ? "Target assistance" : "Target weight")
                    Spacer()
                    TextField("0", value: $item.targetWeight, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                    Text(unit.symbol).foregroundStyle(.secondary)
                }
            }
            Picker("Rest", selection: $item.restSeconds) {
                ForEach([30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { Text(Fmt.seconds($0)).tag($0) }
            }
            TextField("Notes (cues, seat height…)", text: $item.notes, axis: .vertical)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.exercise?.name ?? "Deleted exercise").font(.body.weight(.semibold))
                Text(summary).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var summary: String {
        let reps = item.exercise?.kind == .duration ? Fmt.seconds(item.targetDurationSeconds) : "\(item.repMin)–\(item.repMax) reps"
        let weight = item.targetWeight > 0 ? " · \(Fmt.weight(item.targetWeight, unit))" : ""
        return "\(item.targetSets) × \(reps)\(weight) · rest \(Fmt.seconds(item.restSeconds))"
    }
}
