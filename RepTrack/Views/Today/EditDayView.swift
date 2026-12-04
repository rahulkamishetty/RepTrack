import SwiftUI
import SwiftData

/// Switch what you're training on a day (Chest → Back…) and change its exercises.
struct EditDayView: View {
    let day: Date

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Routine.sortOrder) private var routines: [Routine]
    @Query private var schedule: [ScheduleEntry]

    @State private var session: WorkoutSession?
    @State private var showPicker = false
    @State private var newDayName = ""
    @State private var askNewDay = false
    @State private var renaming: Exercise?
    @State private var renameText = ""
    @State private var savedAsUsual = false

    private var weekday: String { day.formatted(.dateTime.weekday(.wide)) }

    var body: some View {
        let dayName = session?.routine?.name ?? session?.name
        let theme = DayTheme.for(dayName)
        ZStack {
            AnimatedBackground(theme: theme)
            if let session {
                content(session, dayName: dayName)
            }
        }
        .foregroundStyle(.white)
        .onAppear {
            if session == nil {
                session = WorkoutStore.ensureTodaySession(
                    routine: WorkoutStore.scheduledRoutine(on: day, schedule: schedule), context: context, now: day)
            }
        }
        .sheet(isPresented: $showPicker) {
            ExercisePickerSheet(focus: session?.routine?.muscleGroups ?? []) { ex in
                if let session { WorkoutStore.addExercise(ex, to: session, context: context) }
                savedAsUsual = false
            }
        }
        .alert("New day", isPresented: $askNewDay) {
            TextField("e.g. Push, Abs, Upper body", text: $newDayName)
            Button("Create") {
                let name = newDayName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty, let session else { return }
                let r = WorkoutStore.createRoutine(named: name, context: context)
                withAnimation(.spring) { WorkoutStore.switchDay(session, to: r, context: context) }
                newDayName = ""
                savedAsUsual = false
            }
            Button("Cancel", role: .cancel) { newDayName = "" }
        } message: {
            Text("Give it a name. You can then add its exercises.")
        }
        .alert("Rename exercise", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Save") {
                let name = renameText.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { renaming?.name = name; WorkoutStore.save(context) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private func content(_ session: WorkoutSession, dayName: String?) -> some View {
        let exercises = session.orderedExercises.filter { !$0.isSkipped && $0.exercise != nil }
        return List {
            Group {
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }.font(.body.weight(.black))
                }
                .padding(.top, 8)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Calendar.current.isDateInToday(day) ? "TODAY" : weekday.uppercased()) I'M DOING")
                        .font(.footnote.weight(.heavy)).tracking(3).opacity(0.8)
                    Text(dayName.map(TodayView.dayTitle) ?? "Pick a day")
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .contentTransition(.opacity)
                }

                dayPicker(session)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

                if let routine = session.routine {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Muscles").font(.headline)
                        MuscleChips(selected: routine.muscleGroups) { muscles in
                            WorkoutStore.setMuscles(muscles, for: routine, context: context)
                        }
                        Text("Applies to every \(routine.name) day.").font(.caption.weight(.semibold)).opacity(0.7)
                    }
                    .padding(.top, 4)
                }

                HStack {
                    Text("Exercises").font(.headline)
                    Spacer()
                    if exercises.count > 1 { Text("Drag ☰ to reorder").font(.caption.weight(.semibold)).opacity(0.7) }
                }
                .padding(.top, 6)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            ForEach(exercises) { we in
                let logged = we.orderedSets.filter(\.isCompleted).count
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(we.exercise?.name ?? we.exerciseName).font(.body.weight(.bold))
                        if logged > 0 {
                            Text("\(logged) set\(logged == 1 ? "" : "s") logged").font(.caption.weight(.semibold)).opacity(0.75)
                        }
                    }
                    Spacer()
                    Button {
                        renameText = we.exercise?.name ?? ""
                        renaming = we.exercise
                    } label: {
                        Image(systemName: "pencil").padding(6)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.white.opacity(0.85))
                }
                .padding(.vertical, 4)
                .listRowBackground(Rectangle().fill(.ultraThinMaterial))
                .listRowSeparatorTint(.white.opacity(0.25))
            }
            .onDelete { offsets in
                for i in offsets { WorkoutStore.removeExercise(exercises[i], context: context) }
                savedAsUsual = false
                Haptics.tap()
            }
            .onMove { from, to in
                WorkoutStore.moveExercises(in: session, from: from, to: to, context: context)
                savedAsUsual = false
            }

            Group {
                Button { showPicker = true } label: {
                    Label("Add exercise", systemImage: "plus.circle.fill")
                }
                .buttonStyle(PillButtonStyle())
                .padding(.top, 8)

                if dayName != nil && !exercises.isEmpty {
                    Button {
                        WorkoutStore.saveAsUsual(session, context: context)
                        withAnimation(.spring) { savedAsUsual = true }
                        Haptics.success()
                    } label: {
                        Label(savedAsUsual ? "Saved for every \(weekday)" : "Save for every \(weekday)",
                              systemImage: savedAsUsual ? "checkmark.circle.fill" : "repeat")
                    }
                    .buttonStyle(PillButtonStyle(filled: savedAsUsual, tint: DayTheme.for(dayName).colors[1]))
                    .disabled(savedAsUsual)

                    Text("Changes apply to this \(weekday) only — tap “Save for every \(weekday)” to make this your usual \(weekday) workout.")
                        .font(.caption.weight(.semibold)).opacity(0.75)
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
        .animation(.spring(duration: 0.4), value: exercises.map(\.id))
    }

    private func dayPicker(_ session: WorkoutSession) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(routines) { r in
                    Button {
                        guard session.routine?.id != r.id else { return }
                        withAnimation(.spring(duration: 0.45)) { WorkoutStore.switchDay(session, to: r, context: context) }
                        savedAsUsual = false
                        Haptics.tap()
                    } label: {
                        DayTile(name: r.name, selected: session.routine?.id == r.id)
                    }
                    .buttonStyle(.plain)
                }
                Button { askNewDay = true } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "plus").font(.title2.weight(.bold))
                            .frame(width: 62, height: 62)
                            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5])).opacity(0.7))
                        Text("New day").font(.caption.weight(.bold))
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
        }
    }
}

// MARK: - Exercise picker

struct ExercisePickerSheet: View {
    /// The day's muscles. Their exercises are listed first and new exercises default to the first one.
    var focus: [MuscleGroup] = []
    let onPick: (Exercise) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var editing: ExerciseDraft?
    @State private var deleting: Exercise?

    var body: some View {
        let term = search.trimmingCharacters(in: .whitespaces)
        let filtered = term.isEmpty ? exercises : exercises.filter { $0.name.localizedCaseInsensitiveContains(term) }
        let forDay = filtered.filter { focus.contains($0.primaryMuscle) }
        let others = filtered.filter { !focus.contains($0.primaryMuscle) }
        let groups = Dictionary(grouping: others) { $0.primaryMuscle.category }
        let keys = MuscleGroup.categoryOrder.filter { groups[$0] != nil }
        let exact = exercises.contains { $0.name.caseInsensitiveCompare(term) == .orderedSame }

        NavigationStack {
            List {
                if !exact {
                    Button {
                        editing = ExerciseDraft(name: term, muscle: focus.first ?? .chest)
                    } label: {
                        Label(term.isEmpty ? "Create a new exercise" : "Add “\(term)” as a new exercise",
                              systemImage: "plus.circle.fill").font(.body.weight(.semibold))
                    }
                }
                if !forDay.isEmpty {
                    Section("For this day · \(focus.joinedNames)") {
                        ForEach(forDay) { row($0) }
                    }
                }
                ForEach(keys, id: \.self) { key in
                    Section(key) {
                        ForEach(groups[key] ?? []) { row($0) }
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search or type a new name")
            .navigationTitle("Add exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink("Edit list") { ExercisesView() }
                }
            }
            .sheet(item: $editing) { draft in
                ExerciseEditorSheet(draft: draft) { ex in
                    if draft.exercise == nil { pick(ex) }
                }
            }
            .confirmationDialog("Delete \(deleting?.name ?? "")?",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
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

    private func row(_ ex: Exercise) -> some View {
        Button { pick(ex) } label: {
            HStack {
                Text(ex.name)
                Spacer()
                Text(ex.equipment.displayName).font(.caption).foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(.primary)
        .swipeActions {
            Button("Delete", role: .destructive) { deleting = ex }
            Button("Edit") { editing = ExerciseDraft(ex) }.tint(.blue)
        }
    }

    private func pick(_ ex: Exercise) {
        onPick(ex)
        Haptics.tap()
        dismiss()
    }
}
