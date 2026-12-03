import SwiftUI
import SwiftData

struct ExerciseLibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var creating = false

    var body: some View {
        let filtered = exercises.filter {
            search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
                || $0.primaryMuscle.displayName.localizedCaseInsensitiveContains(search)
        }
        let grouped = Dictionary(grouping: filtered) { $0.primaryMuscle.category }
        List {
            ForEach(MuscleGroup.categoryOrder, id: \.self) { cat in
                if let items = grouped[cat] {
                    Section(cat) {
                        ForEach(items) { ex in
                            NavigationLink { ExerciseDetailView(exercise: ex) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ex.name)
                                    Text("\(ex.equipment.displayName) · \(ex.kind.displayName)\(ex.isCustom ? " · Custom" : "")")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .deleteDisabled(!ex.isCustom)
                        }
                        .onDelete { offsets in
                            for i in offsets where items[i].isCustom { context.delete(items[i]) }
                            try? context.save()
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Search \(exercises.count) exercises")
        .navigationTitle("Exercise Library")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { creating = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Create custom exercise")
            }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { ExerciseEditorView(exercise: nil) }
        }
    }
}

// MARK: - Detail

struct ExerciseDetailView: View {
    let exercise: Exercise
    @Query private var sessions: [WorkoutSession]
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @State private var editing = false

    var body: some View {
        let history = HistoryIndex(sessions: sessions).history(for: exercise.id)
        let bests = PRDetector.bests(for: history)
        let records = PRDetector.events(for: history)

        List {
            Section {
                LabeledContent("Primary", value: exercise.primaryMuscle.displayName)
                if !exercise.secondaryMuscles.isEmpty {
                    LabeledContent("Secondary", value: exercise.secondaryMuscles.map(\.displayName).joined(separator: ", "))
                }
                LabeledContent("Equipment", value: exercise.equipment.displayName)
                LabeledContent("Tracking", value: exercise.kind.displayName)
                LabeledContent("Increment", value: Fmt.weight(AppSettings.increment(for: exercise), unit))
            }
            if !exercise.instructions.isEmpty {
                Section("How to perform") { Text(exercise.instructions).font(.subheadline) }
            }

            if let last = history.last {
                Section("Previous workout · \(last.date.formatted(date: .abbreviated, time: .omitted))") {
                    ForEach(Array(last.sets.enumerated()), id: \.offset) { i, s in
                        HStack {
                            SetTypeBadge(type: s.type, number: i + 1)
                            Text(Fmt.set(s, kind: exercise.kind, unit: unit)).monospacedDigit()
                        }
                    }
                }
                Section("Personal best") {
                    switch exercise.kind {
                    case .weighted:
                        LabeledContent("Heaviest weight", value: Fmt.weight(bests.heaviest ?? 0, unit))
                        LabeledContent("Est. 1RM (Epley)", value: bests.oneRepMax.map { Fmt.weight($0, unit) } ?? "n/a")
                        LabeledContent("Best session volume", value: Fmt.volume(bests.volume ?? 0, unit))
                    case .bodyweight:
                        LabeledContent("Most reps", value: "\(bests.mostReps ?? 0)")
                        if (bests.heaviest ?? 0) > 0 { LabeledContent("Heaviest added", value: Fmt.weight(bests.heaviest ?? 0, unit)) }
                    case .assisted:
                        LabeledContent("Least assistance", value: Fmt.weight(bests.leastAssistance ?? 0, unit))
                        LabeledContent("Most reps", value: "\(bests.mostReps ?? 0)")
                    case .duration:
                        LabeledContent("Longest hold", value: Fmt.seconds(bests.longestHold ?? 0))
                    }
                }
                Section("Progress") {
                    ExerciseProgressChart(points: history, kind: exercise.kind, unit: unit)
                }
                if !records.isEmpty {
                    Section("Records") {
                        ForEach(records.reversed()) { r in
                            let t = r.describe(unit: unit)
                            HStack {
                                Image(systemName: "trophy.fill").foregroundStyle(Color.record)
                                Text("\(r.kind.displayName): \(t.previous) → \(t.new)").font(.subheadline)
                                Spacer()
                                Text(r.date.formatted(.dateTime.month(.abbreviated).day())).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("All sessions (\(history.count))") {
                    ForEach(history.reversed()) { p in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(p.date.formatted(date: .abbreviated, time: .omitted)).font(.subheadline.weight(.semibold))
                                Spacer()
                                if let e = p.estimatedOneRepMax {
                                    Text("e1RM \(Fmt.weight(e, unit))").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Text(p.sets.map { ($0.type == .warmup ? "W " : $0.type == .drop ? "D " : "") + Fmt.set($0, kind: p.kind, unit: unit) }
                                .joined(separator: " · "))
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Section {
                    Text("You haven't logged this exercise yet. Your first session becomes the baseline for progress and records.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(exercise.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Edit") { editing = true } }
        }
        .sheet(isPresented: $editing) {
            NavigationStack { ExerciseEditorView(exercise: exercise) }
        }
    }
}

// MARK: - Editor (create custom / edit)

struct ExerciseEditorView: View {
    let exercise: Exercise?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs

    @State private var name = ""
    @State private var primary: MuscleGroup = .chest
    @State private var secondary: Set<MuscleGroup> = []
    @State private var equipment: Equipment = .barbell
    @State private var kind: ExerciseKind = .weighted
    @State private var instructions = ""
    @State private var increment: Double?

    var body: some View {
        Form {
            Section {
                TextField("Exercise name", text: $name)
                Picker("Primary muscle", selection: $primary) {
                    ForEach(MuscleGroup.allCases) { Text($0.displayName).tag($0) }
                }
                Picker("Equipment", selection: $equipment) {
                    ForEach(Equipment.allCases) { Text($0.displayName).tag($0) }
                }
                Picker("Tracking", selection: $kind) {
                    ForEach(ExerciseKind.allCases) { Text($0.displayName).tag($0) }
                }
            } footer: {
                Text(kindHelp)
            }
            Section("Secondary muscles") {
                ForEach(MuscleGroup.allCases.filter { $0 != primary }) { m in
                    Button {
                        if secondary.contains(m) { secondary.remove(m) } else { secondary.insert(m) }
                    } label: {
                        HStack {
                            Text(m.displayName).foregroundStyle(.primary)
                            Spacer()
                            if secondary.contains(m) { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                        }
                    }
                }
            }
            Section {
                HStack {
                    Text("Custom increment")
                    Spacer()
                    TextField(Fmt.number(equipment.defaultIncrement(unit: unit)), value: $increment, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                    Text(unit.symbol).foregroundStyle(.secondary)
                }
            } footer: {
                Text("Leave empty to use the equipment default.")
            }
            Section("Instructions") {
                TextField("Setup and technique cues", text: $instructions, axis: .vertical)
                    .lineLimit(3...10)
            }
        }
        .navigationTitle(exercise == nil ? "New Exercise" : "Edit Exercise")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear(perform: load)
    }

    private var kindHelp: String {
        switch kind {
        case .weighted: "Weight × reps. Volume and estimated 1RM are calculated."
        case .bodyweight: "Reps with your body weight. The weight field is optional added load (belt, vest)."
        case .assisted: "Weight field is assistance — lower means stronger. No volume or 1RM."
        case .duration: "Logged in seconds (e.g. planks)."
        }
    }

    private func load() {
        guard let e = exercise else { return }
        name = e.name
        primary = e.primaryMuscle
        secondary = Set(e.secondaryMuscles)
        equipment = e.equipment
        kind = e.kind
        instructions = e.instructions
        increment = e.incrementOverride
    }

    private func save() {
        let target = exercise ?? {
            let e = Exercise(name: name, primary: primary, equipment: equipment, isCustom: true)
            context.insert(e)
            return e
        }()
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.primaryMuscle = primary
        target.secondaryMuscles = Array(secondary.subtracting([primary])).sorted { $0.rawValue < $1.rawValue }
        target.equipment = equipment
        target.kind = kind
        target.instructions = instructions
        target.incrementOverride = (increment ?? 0) > 0 ? increment : nil
        try? context.save()
        dismiss()
    }
}
