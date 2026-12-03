import SwiftUI
import SwiftData

struct ActiveWorkoutView: View {
    @Bindable var viewModel: ActiveWorkoutViewModel
    @Environment(AppState.self) private var appState
    @Environment(RestTimer.self) private var timer
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs

    @State private var showAddExercise = false
    @State private var replacing: WorkoutExercise?
    @State private var showReorder = false
    @State private var confirmFinish = false
    @State private var confirmDiscard = false
    @State private var summary: FinishedSummary?

    private var session: WorkoutSession { viewModel.session }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    header
                    if session.isPaused { pausedBanner }
                    ForEach(session.orderedExercises) { we in
                        ExerciseCard(we: we, viewModel: viewModel, unit: unit,
                                     onReplace: { replacing = we })
                    }
                    addExerciseButton
                    Button(role: .destructive) { confirmDiscard = true } label: {
                        Text("Discard Workout").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 8)
                }
                .padding()
                .padding(.bottom, timer.isActive ? 120 : 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.screenBackground)
            .navigationTitle(session.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .overlay(alignment: .bottom) {
                if timer.isActive {
                    RestTimerBar()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .overlay(alignment: .top) {
                if let c = viewModel.celebration {
                    PRBanner(celebration: c) {
                        withAnimation(.snappy) { viewModel.celebration = nil }
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .padding(.top, 4)
                }
            }
            .animation(.snappy, value: timer.isActive)
            .animation(.snappy, value: viewModel.celebration)
            .sheet(isPresented: $showAddExercise) {
                ExercisePickerView(multiSelect: true) { picked in picked.forEach(viewModel.addExercise) }
            }
            .sheet(item: $replacing) { we in
                ExercisePickerView(multiSelect: false) { picked in
                    if let ex = picked.first { viewModel.replaceExercise(we, with: ex) }
                }
            }
            .sheet(isPresented: $showReorder) { ReorderExercisesSheet(viewModel: viewModel) }
            .sheet(item: $summary, onDismiss: { appState.endWorkout() }) { s in
                WorkoutSummaryView(summary: s, unit: unit)
            }
            .confirmationDialog("Finish workout?", isPresented: $confirmFinish, titleVisibility: .visible) {
                Button("Finish & Save") { finish() }
            } message: {
                let remaining = viewModel.totalSetCount - viewModel.completedSetCount
                Text(remaining > 0 ? "\(remaining) unchecked set(s) won't be saved." : "Great work — all sets completed.")
            }
            .alert("Discard this workout?", isPresented: $confirmDiscard) {
                Button("Discard", role: .destructive) {
                    viewModel.discard()
                    appState.endWorkout()
                }
                Button("Keep Logging", role: .cancel) {}
            } message: {
                Text("All sets logged in this workout will be permanently deleted.")
            }
        }
        .interactiveDismissDisabled()
    }

    // MARK: - Pieces

    private var header: some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                TextField("Workout name", text: Binding(
                    get: { session.name }, set: { session.name = $0; viewModel.save() }))
                    .font(.title2.weight(.bold))
                Spacer()
            }
            HStack(spacing: 0) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    metric("Duration", Fmt.duration(session.duration(at: ctx.date)))
                }
                metric("Sets", "\(viewModel.completedSetCount)/\(viewModel.totalSetCount)")
                metric("Volume", Fmt.volume(viewModel.currentVolume, unit))
            }
            ProgressView(value: Double(viewModel.completedSetCount), total: Double(max(1, viewModel.totalSetCount)))
                .tint(.green)
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit()).contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var pausedBanner: some View {
        HStack {
            Image(systemName: "pause.circle.fill")
            Text("Workout paused — the clock is stopped.")
            Spacer()
            Button("Resume") { viewModel.togglePause() }.buttonStyle(.borderedProminent).controlSize(.small)
        }
        .font(.subheadline)
        .padding()
        .background(Color.decrease.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
    }

    private var addExerciseButton: some View {
        Button { showAddExercise = true } label: {
            Label("Add Exercise", systemImage: "plus").frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { appState.isWorkoutPresented = false } label: {
                Image(systemName: "chevron.down")
            }
            .accessibilityLabel("Minimize workout")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { viewModel.togglePause() } label: {
                    session.isPaused ? Label("Resume", systemImage: "play") : Label("Pause", systemImage: "pause")
                }
                Button { showReorder = true } label: { Label("Reorder Exercises", systemImage: "arrow.up.arrow.down") }
                Button { showAddExercise = true } label: { Label("Add Exercise", systemImage: "plus") }
                Menu {
                    ForEach(RestTimer.presets, id: \.self) { s in
                        Button(Fmt.seconds(s)) { timer.start(seconds: s) }
                    }
                } label: { Label("Start Rest Timer", systemImage: "timer") }
                Divider()
                Button(role: .destructive) { confirmDiscard = true } label: { Label("Discard Workout", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Finish") { confirmFinish = true }
                .fontWeight(.bold)
                .disabled(viewModel.completedSetCount == 0)
        }
    }

    private func finish() {
        let duration = session.duration()
        viewModel.finish()
        summary = FinishedSummary(
            name: session.name, duration: duration,
            exercises: session.orderedExercises.filter { !$0.isSkipped }.count,
            sets: session.orderedExercises.reduce(0) { $0 + $1.completedWorkingSets.count },
            volume: viewModel.currentVolume,
            records: viewModel.sessionRecords())
    }
}

// MARK: - Exercise card

struct ExerciseCard: View {
    @Bindable var we: WorkoutExercise
    let viewModel: ActiveWorkoutViewModel
    let unit: WeightUnit
    var onReplace: () -> Void

    @AppStorage(SettingsKey.showRPE) private var showRPE = false
    @State private var showRecommendation = true
    @State private var showNotes = false
    @State private var showInfo = false

    var body: some View {
        let previous = viewModel.previous(for: we)
        Card(padding: 14) {
            header(previous)
            if we.isSkipped {
                Text("Skipped").font(.subheadline).foregroundStyle(.secondary)
            } else {
                if let rec = viewModel.recommendation(for: we), showRecommendation {
                    RecommendationView(rec: rec, unit: unit,
                                       onApply: { viewModel.applyRecommendation(rec, to: we) },
                                       onHide: { withAnimation { showRecommendation = false } })
                }
                columnHeader
                let sets = we.orderedSets
                ForEach(Array(sets.enumerated()), id: \.element.id) { _, set in
                    SetRow(set: set, we: we, number: workingNumber(set, in: sets),
                           previous: viewModel.previousSet(for: set, in: we),
                           viewModel: viewModel, unit: unit, showRPE: showRPE)
                }
                addSetButtons
                if we.orderedSets.contains(where: \.isCompleted) { effortPicker }
                if showNotes || !we.notes.isEmpty {
                    TextField("Notes for this exercise", text: Binding(
                        get: { we.notes }, set: { we.notes = $0; viewModel.save() }), axis: .vertical)
                        .font(.subheadline)
                        .padding(10)
                        .background(Color.fieldBackground, in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .opacity(we.isSkipped ? 0.6 : 1)
        .sheet(isPresented: $showInfo) {
            if let ex = we.exercise { NavigationStack { ExerciseDetailView(exercise: ex) } }
        }
    }

    private func header(_ previous: ExercisePerformance?) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Button { showInfo = true } label: {
                    Text(we.exercise?.name ?? we.exerciseName)
                        .font(.headline)
                        .foregroundStyle(Color.accentColor)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                Group {
                    if let previous {
                        Text("Previous workout: \(previous.date.formatted(.dateTime.month(.wide).day()))")
                    } else {
                        Text("First time — this sets your baseline")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Button { showNotes = true } label: { Label("Add Note", systemImage: "note.text") }
                Button { withAnimation { showRecommendation.toggle() } } label: {
                    Label(showRecommendation ? "Hide Suggestion" : "Show Suggestion", systemImage: "lightbulb")
                }
                Picker(selection: Binding(get: { we.restSeconds }, set: { we.restSeconds = $0; viewModel.save() })) {
                    ForEach([30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { Text(Fmt.seconds($0)).tag($0) }
                } label: { Label("Rest: \(Fmt.seconds(we.restSeconds))", systemImage: "timer") }
                Picker(selection: Binding(
                    get: { "\(we.repMin)-\(we.repMax)" },
                    set: { tag in
                        let parts = tag.split(separator: "-").compactMap { Int($0) }
                        guard parts.count == 2 else { return }
                        we.repMin = parts[0]; we.repMax = parts[1]; viewModel.save()
                    })) {
                    ForEach(Self.repRanges(including: (we.repMin, we.repMax)), id: \.self) { tag in
                        Text(tag.replacingOccurrences(of: "-", with: "–") + " reps").tag(tag)
                    }
                } label: { Label("Rep range: \(we.repMin)–\(we.repMax)", systemImage: "number") }
                Divider()
                Button(action: onReplace) { Label("Replace Exercise", systemImage: "arrow.triangle.2.circlepath") }
                Button { viewModel.toggleSkip(we) } label: {
                    Label(we.isSkipped ? "Unskip" : "Skip Exercise", systemImage: "forward")
                }
                Button(role: .destructive) { viewModel.removeExercise(we) } label: {
                    Label("Remove Exercise", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis").font(.title3).frame(width: 36, height: 30)
            }
        }
    }

    private var columnHeader: some View {
        HStack(spacing: 8) {
            Text("SET").frame(width: 30)
            Text("PREVIOUS").frame(maxWidth: .infinity, alignment: .leading)
            Text(we.kind == .duration ? "TIME" : we.kind.weightLabel.uppercased() + " (\(unit.symbol))").frame(width: 100)
            if we.kind != .duration { Text("REPS").frame(width: 78) }
            Image(systemName: "checkmark").frame(width: 36)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    private var addSetButtons: some View {
        HStack {
            Button { viewModel.addSet(to: we) } label: { Label("Add Set", systemImage: "plus") }
            Spacer()
            Menu {
                Button { viewModel.addSet(to: we, type: .warmup) } label: { Label("Warm-up Set", systemImage: "w.circle") }
                Button { viewModel.addSet(to: we, type: .drop) } label: { Label("Drop Set", systemImage: "arrow.down.right.circle") }
            } label: {
                Label("Other", systemImage: "chevron.down").labelStyle(.titleAndIcon)
            }
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.borderless)
        .padding(.top, 2)
    }

    private var effortPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How did it feel?").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(EffortFeedback.allCases) { e in
                    Button {
                        we.effort = we.effort == e ? nil : e
                        viewModel.save()
                        Haptics.tap()
                    } label: {
                        Label(e.displayName, systemImage: e.symbol)
                            .font(.caption2.weight(.medium))
                            .labelStyle(.titleAndIcon)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 8).padding(.vertical, 6)
                            .frame(maxWidth: .infinity)
                            .background(we.effort == e ? Color.accentColor.opacity(0.2) : Color.fieldBackground,
                                        in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 4)
    }

    static func repRanges(including current: (Int, Int)) -> [String] {
        var tags = ["1-5", "3-5", "4-6", "5-8", "6-10", "8-12", "10-15", "12-15", "15-20", "20-30", "30-60"]
        let cur = "\(current.0)-\(current.1)"
        if !tags.contains(cur) { tags.insert(cur, at: 0) }
        return tags
    }

    private func workingNumber(_ set: SetLog, in sets: [SetLog]) -> Int {
        (sets.filter { $0.type == .working }.firstIndex { $0.id == set.id } ?? 0) + 1
    }
}

// MARK: - Set row

struct SetRow: View {
    @Bindable var set: SetLog
    let we: WorkoutExercise
    let number: Int
    let previous: PerformedSet?
    let viewModel: ActiveWorkoutViewModel
    let unit: WeightUnit
    let showRPE: Bool

    @State private var editingField: NumberEntrySheet.Field?

    var body: some View {
        let records = viewModel.records(for: set, in: we)
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Set type", selection: Binding(get: { set.type }, set: { viewModel.setType(set, to: $0, in: we) })) {
                        ForEach(SetType.allCases) { Text($0.displayName).tag($0) }
                    }
                    Button(role: .destructive) { viewModel.removeSet(set, from: we) } label: {
                        Label("Delete Set", systemImage: "trash")
                    }
                } label: {
                    SetTypeBadge(type: set.type, number: number)
                }

                Button {
                    if let previous { copyPrevious(previous) }
                } label: {
                    Text(previous.map { Fmt.set($0, kind: we.kind, unit: unit) } ?? "—")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(previous == nil ? "No previous set" : "Previous: \(Fmt.set(previous!, kind: we.kind, unit: unit)). Tap to copy.")

                if we.kind == .duration {
                    StepperField(value: Fmt.seconds(set.durationSeconds),
                                 onMinus: { viewModel.adjustDuration(set, by: -5) },
                                 onPlus: { viewModel.adjustDuration(set, by: 5) },
                                 onTap: { editingField = .duration })
                        .frame(width: 100 + 78 + 8)
                } else {
                    StepperField(value: Fmt.number(set.weight),
                                 onMinus: { viewModel.adjustWeight(set, in: we, by: -1) },
                                 onPlus: { viewModel.adjustWeight(set, in: we, by: 1) },
                                 onTap: { editingField = .weight },
                                 dimmed: set.weight == 0 && we.kind != .weighted)
                        .frame(width: 100)
                    StepperField(value: "\(set.reps)",
                                 onMinus: { viewModel.adjustReps(set, by: -1) },
                                 onPlus: { viewModel.adjustReps(set, by: 1) },
                                 onTap: { editingField = .reps })
                        .frame(width: 78)
                }

                Button { withAnimation(.snappy) { viewModel.toggleComplete(set, in: we) } } label: {
                    Image(systemName: set.isCompleted ? "checkmark.square.fill" : "square")
                        .font(.title2)
                        .foregroundStyle(set.isCompleted ? Color.green : Color.secondary)
                        .symbolEffect(.bounce, value: set.isCompleted)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(set.isCompleted ? "Completed. Tap to undo" : "Mark set complete")
            }

            if showRPE || !records.isEmpty {
                HStack(spacing: 8) {
                    if showRPE && set.type != .warmup {
                        Menu {
                            Button("None") { set.rpe = nil; viewModel.save() }
                            ForEach([6.0, 6.5, 7.0, 7.5, 8.0, 8.5, 9.0, 9.5, 10.0], id: \.self) { v in
                                Button("RPE \(Fmt.number(v)) · \(max(0, Int(10 - v))) RIR") { set.rpe = v; viewModel.save() }
                            }
                        } label: {
                            Text(set.rpe.map { "RPE \(Fmt.number($0)) · RIR \(set.rir ?? 0)" } ?? "Add RPE")
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Color.fieldBackground, in: Capsule())
                        }
                    }
                    if !records.isEmpty {
                        Label(records.map(\.displayName).joined(separator: " · "), systemImage: "trophy.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.record)
                            .transition(.scale.combined(with: .opacity))
                    }
                    Spacer()
                }
                .padding(.leading, 38)
            }
        }
        .padding(.vertical, 2)
        .background(set.isCompleted ? Color.green.opacity(0.08) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .sheet(item: $editingField) { field in
            NumberEntrySheet(field: field, initial: initialValue(field), unit: unit) { value in
                switch field {
                case .weight: set.weight = max(0, value)
                case .reps: set.reps = max(0, Int(value))
                case .duration: set.durationSeconds = max(0, Int(value))
                }
                viewModel.save()
            }
            .presentationDetents([.height(230)])
        }
    }

    private func initialValue(_ f: NumberEntrySheet.Field) -> Double {
        switch f {
        case .weight: set.weight
        case .reps: Double(set.reps)
        case .duration: Double(set.durationSeconds)
        }
    }

    private func copyPrevious(_ p: PerformedSet) {
        set.weight = p.weight
        set.reps = p.reps
        set.durationSeconds = p.durationSeconds
        Haptics.tap()
        viewModel.save()
    }
}

/// Keyboard entry for a precise value.
struct NumberEntrySheet: View {
    enum Field: String, Identifiable { case weight, reps, duration; var id: String { rawValue } }

    let field: Field
    let initial: Double
    let unit: WeightUnit
    var onSave: (Double) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack {
                    TextField("0", text: $text)
                        .keyboardType(field == .weight ? .decimalPad : .numberPad)
                        .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                        .multilineTextAlignment(.center)
                        .focused($focused)
                    Text(suffix).font(.title3).foregroundStyle(.secondary)
                }
                .padding()
                .background(Color.fieldBackground, in: RoundedRectangle(cornerRadius: 14))
            }
            .padding()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let v = Double(text.replacingOccurrences(of: ",", with: ".")) { onSave(v) }
                        dismiss()
                    }
                }
            }
            .onAppear {
                text = initial == 0 ? "" : Fmt.number(initial)
                focused = true
            }
        }
    }

    private var title: String {
        switch field { case .weight: "Weight"; case .reps: "Reps"; case .duration: "Seconds" }
    }

    private var suffix: String {
        switch field { case .weight: unit.symbol; case .reps: "reps"; case .duration: "sec" }
    }
}

// MARK: - Recommendation

struct RecommendationView: View {
    let rec: Recommendation
    let unit: WeightUnit
    var onApply: () -> Void
    var onHide: () -> Void
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: rec.symbol).foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rec.headline).font(.subheadline.weight(.semibold))
                    if expanded {
                        Text(rec.explanation).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if rec.plateauDetected {
                            Label("Possible plateau", systemImage: "chart.line.flattrend.xyaxis")
                                .font(.caption2.weight(.semibold)).foregroundStyle(Color.decrease)
                        }
                        DisclaimerText()
                    }
                }
                Spacer(minLength: 0)
                Button { withAnimation(.snappy) { expanded.toggle() } } label: {
                    Image(systemName: expanded ? "chevron.up" : "info.circle").foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(expanded ? "Hide explanation" : "Why?")
            }
            if rec.action != .firstTime && (rec.weight != nil || rec.durationSeconds != nil || rec.action == .addReps) {
                HStack {
                    Button("Apply to remaining sets", action: onApply)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    Button("Dismiss", action: onHide)
                        .font(.caption)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(10)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var tint: Color {
        switch rec.action {
        case .increase: .green
        case .reduce, .recover: .decrease
        default: .accentColor
        }
    }
}

// MARK: - Rest timer bar

struct RestTimerBar: View {
    @Environment(RestTimer.self) private var timer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let remaining = timer.remaining(at: ctx.date)
            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(timer.isPaused ? "REST PAUSED" : "REST")
                            .font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                        Text(Fmt.duration(remaining.rounded(.up)))
                            .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText(countsDown: true))
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        timerButton("−15") { timer.extend(by: -15) }
                        timerButton("+15") { timer.extend(by: 15) }
                        Button { timer.isPaused ? timer.resume() : timer.pause() } label: {
                            Image(systemName: timer.isPaused ? "play.fill" : "pause.fill").frame(width: 40, height: 40)
                        }
                        .buttonStyle(.bordered)
                        .clipShape(Circle())
                        Button { timer.skip() } label: {
                            Text("Skip").font(.subheadline.weight(.semibold)).frame(height: 40)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                ProgressView(value: min(1, max(0, 1 - remaining / max(1, timer.totalDuration))))
                    .tint(.accentColor)
                HStack {
                    ForEach(RestTimer.presets, id: \.self) { s in
                        Button(Fmt.seconds(s)) { timer.start(seconds: s, exerciseName: timer.exerciseName) }
                            .font(.caption.weight(.medium))
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(16)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 16, y: 6)
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
        }
    }

    private func timerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold).monospacedDigit()).frame(height: 40)
        }
        .buttonStyle(.bordered)
    }
}

// MARK: - Reorder

struct ReorderExercisesSheet: View {
    let viewModel: ActiveWorkoutViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(viewModel.session.orderedExercises) { we in
                    Text(we.exercise?.name ?? we.exerciseName)
                }
                .onMove(perform: viewModel.moveExercises)
                .onDelete { offsets in
                    let list = viewModel.session.orderedExercises
                    offsets.map { list[$0] }.forEach(viewModel.removeExercise)
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

// MARK: - Summary

struct FinishedSummary: Identifiable {
    let id = UUID()
    let name: String
    let duration: TimeInterval
    let exercises: Int
    let sets: Int
    let volume: Double
    let records: [PersonalRecordEvent]
}

struct WorkoutSummaryView: View {
    let summary: FinishedSummary
    let unit: WeightUnit
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(.green)
                        .symbolEffect(.bounce, value: summary.id)
                    Text("Workout Complete").font(.largeTitle.weight(.bold))
                    Text(summary.name).font(.title3).foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        StatTile(title: "Duration", value: Fmt.shortDuration(summary.duration), symbol: "clock")
                        StatTile(title: "Exercises", value: "\(summary.exercises)", symbol: "list.bullet")
                        StatTile(title: "Working sets", value: "\(summary.sets)", symbol: "square.stack.3d.up")
                        StatTile(title: "Volume", value: Fmt.volume(summary.volume, unit), symbol: "scalemass")
                    }

                    if !summary.records.isEmpty {
                        Card {
                            SectionTitle(title: "Personal records 🏆")
                            ForEach(summary.records) { pr in
                                let t = pr.describe(unit: unit)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(pr.exerciseName) — \(pr.kind.displayName)").font(.subheadline.weight(.semibold))
                                    Text("Previous best: \(t.previous) · New best: \(t.new)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
