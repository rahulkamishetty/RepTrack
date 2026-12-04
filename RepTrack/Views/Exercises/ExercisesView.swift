import SwiftUI
import SwiftData

// MARK: - Muscle chooser

/// Tap muscles on or off, e.g. Push = Chest + Shoulders + Triceps.
struct MuscleChips: View {
    let selected: [MuscleGroup]
    let onChange: ([MuscleGroup]) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
            ForEach(MuscleGroup.allCases) { m in
                let on = selected.contains(m)
                Button {
                    var next = Set(selected)
                    if on { next.remove(m) } else { next.insert(m) }
                    guard !next.isEmpty else { return } // a day trains at least one muscle
                    onChange(MuscleGroup.allCases.filter(next.contains))
                    Haptics.tap()
                } label: {
                    HStack(spacing: 4) {
                        if on { Image(systemName: "checkmark").font(.caption.weight(.black)) }
                        Text(m.displayName).font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(on ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.15)), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(on ? 0 : 0.35)))
                    .foregroundStyle(on ? Color.black : Color.white)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(.spring(duration: 0.3), value: selected)
    }
}

extension Array where Element == MuscleGroup {
    /// "Chest · Shoulders · Triceps"
    var joinedNames: String { map(\.displayName).joined(separator: " · ") }
}

// MARK: - Exercise list

/// Every exercise you can pick. Add your own, edit any of them, or delete the ones you don't use.
struct ExercisesView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var editing: ExerciseDraft?
    @State private var deleting: Exercise?

    var body: some View {
        let term = search.trimmingCharacters(in: .whitespaces)
        let filtered = term.isEmpty ? exercises : exercises.filter { $0.name.localizedCaseInsensitiveContains(term) }
        let groups = Dictionary(grouping: filtered) { $0.primaryMuscle.category }
        let keys = MuscleGroup.categoryOrder.filter { groups[$0] != nil }

        List {
            if filtered.isEmpty {
                Button { editing = ExerciseDraft(name: term) } label: {
                    Label(term.isEmpty ? "Add an exercise" : "Add “\(term)”", systemImage: "plus.circle.fill")
                }
            }
            ForEach(keys, id: \.self) { key in
                Section(key) {
                    ForEach(groups[key] ?? []) { ex in
                        Button { editing = ExerciseDraft(ex) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ex.name).foregroundStyle(.primary)
                                Text("\(ex.primaryMuscle.displayName) · \(ex.equipment.displayName)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button("Delete", role: .destructive) { deleting = ex }
                        }
                    }
                }
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
        .navigationTitle("Exercises")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { editing = ExerciseDraft(name: term) } label: { Label("Add exercise", systemImage: "plus") }
            }
        }
        .sheet(item: $editing) { draft in
            ExerciseEditorSheet(draft: draft)
        }
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete exercise", role: .destructive) {
                if let deleting { WorkoutStore.deleteExercise(deleting, context: context) }
                deleting = nil
            }
        } message: {
            Text("It's removed from your list and from your days. Workouts you already logged keep it.")
        }
    }
}

// MARK: - Add / edit one exercise

struct ExerciseDraft: Identifiable {
    let id = UUID()
    var exercise: Exercise?
    var name = ""
    var muscle: MuscleGroup = .chest
    var equipment: Equipment = .other
    var kind: ExerciseKind = .weighted

    init(name: String = "", muscle: MuscleGroup = .chest) {
        self.name = name
        self.muscle = muscle
    }

    init(_ ex: Exercise) {
        exercise = ex
        name = ex.name
        muscle = ex.primaryMuscle
        equipment = ex.equipment
        kind = ex.kind
    }
}

struct ExerciseEditorSheet: View {
    @State var draft: ExerciseDraft
    var onSaved: (Exercise) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var nameTaken = false
    @State private var confirmDelete = false
    @FocusState private var nameFocused: Bool

    private var isNew: Bool { draft.exercise == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Exercise name", text: $draft.name)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onChange(of: draft.name) { _, _ in nameTaken = false }
                } header: {
                    Text("Name")
                } footer: {
                    if nameTaken { Text("You already have an exercise with this name.").foregroundStyle(.red) }
                }

                Section("Main muscle") {
                    Picker("Main muscle", selection: $draft.muscle) {
                        ForEach(MuscleGroup.allCases) { Text($0.displayName).tag($0) }
                    }
                    Picker("Equipment", selection: $draft.equipment) {
                        ForEach(Equipment.allCases) { Text($0.displayName).tag($0) }
                    }
                    Picker("How you log it", selection: $draft.kind) {
                        ForEach(ExerciseKind.allCases) { Text($0.displayName).tag($0) }
                    }
                }

                if !isNew {
                    Section {
                        Button("Delete exercise", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("Workouts you already logged keep it.")
                    }
                }
            }
            .navigationTitle(isNew ? "New exercise" : "Edit exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.bold)
                        .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { if isNew { nameFocused = true } }
            .confirmationDialog("Delete \(draft.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete exercise", role: .destructive) {
                    if let ex = draft.exercise { WorkoutStore.deleteExercise(ex, context: context) }
                    dismiss()
                }
            } message: {
                Text("It's removed from your list and from your days.")
            }
        }
    }

    private func save() {
        guard let ex = WorkoutStore.saveExercise(draft.exercise, name: draft.name, primary: draft.muscle,
                                                 equipment: draft.equipment, kind: draft.kind, context: context) else {
            nameTaken = true
            return
        }
        Haptics.tap()
        onSaved(ex)
        dismiss()
    }
}
