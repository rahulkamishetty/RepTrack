import SwiftUI
import SwiftData

struct LogSetSheet: View {
    let target: LogTarget
    let routine: Routine?
    let day: Date
    let theme: DayTheme
    let history: HistoryIndex
    /// Called after saving; true when this set beat the heaviest set from last time.
    let onSaved: (Bool) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(RestTimer.self) private var timer
    @Query(sort: \WorkoutSession.startedAt) private var sessions: [WorkoutSession]
    @AppStorage(SettingsKey.weightUnit) private var unitRaw = WeightUnit.lbs.rawValue
    @AppStorage(SettingsKey.autoStartRest) private var autoRest = true

    @State private var weight: Double = 0
    @State private var reps: Int = 10
    @State private var loaded = false
    @FocusState private var typingWeight: Bool

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .lbs }
    private var exercise: Exercise { target.exercise }
    private var last: ExercisePerformance? { WorkoutStore.lastTime(exercise, history: history, now: day) }
    private var todaySets: [SetLog] {
        WorkoutStore.session(on: day, in: sessions)?.orderedExercises
            .first { $0.exercise?.id == exercise.id }?.orderedSets.filter(\.isCompleted) ?? []
    }
    private var setNumber: Int {
        if let e = target.editing, let i = todaySets.firstIndex(where: { $0.id == e.id }) { return i + 1 }
        return todaySets.count + 1
    }

    var body: some View {
        ZStack {
            AnimatedBackground(theme: theme)
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 4) {
                        Text("\(theme.word) · SET \(setNumber)").font(.footnote.weight(.heavy)).tracking(3).opacity(0.8)
                        Text(exercise.name).font(.system(size: 30, weight: .black, design: .rounded))
                            .multilineTextAlignment(.center).minimumScaleFactor(0.6)
                        if let last {
                            Text("Last time: " + last.workSets.map { "\(Fmt.load($0.weight))×\($0.reps)" }.joined(separator: ", "))
                                .font(.subheadline.weight(.semibold)).opacity(0.85).multilineTextAlignment(.center)
                        }
                    }
                    .padding(.top, 28)

                    GlassCard(padding: 20) {
                        VStack(spacing: 14) {
                            Text("WEIGHT").font(.caption.weight(.heavy)).tracking(3).opacity(0.75)
                            HStack(spacing: 10) {
                                stepButton("minus") { weight = max(0, weight - step) }
                                TextField("0", value: $weight, format: .number.precision(.fractionLength(0...2)))
                                    .keyboardType(.decimalPad)
                                    .focused($typingWeight)
                                    .multilineTextAlignment(.center)
                                    .font(.system(size: 76, weight: .black, design: .rounded))
                                    .minimumScaleFactor(0.5)
                                    .contentTransition(.numericText(value: weight))
                                stepButton("plus") { weight += step }
                            }
                            Text(weight > 0 ? unit.symbol : "\(unit.symbol) · 0 = bodyweight").font(.headline).opacity(0.8)
                            if let lastBest = last?.topSet, lastBest.weight > 0 || weight > 0 {
                                ChangeChip(delta: weight - lastBest.weight, suffix: unit.symbol)
                                    .animation(.spring, value: weight)
                            }
                            Divider().overlay(.white.opacity(0.3))
                            Text("REPS").font(.caption.weight(.heavy)).tracking(3).opacity(0.75)
                            repsPicker
                        }
                        .frame(maxWidth: .infinity)
                    }

                    if !todaySets.isEmpty {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Today's sets").font(.headline)
                                ForEach(Array(todaySets.enumerated()), id: \.element.id) { i, s in
                                    HStack {
                                        Text("\(i + 1)").font(.subheadline.weight(.black))
                                            .frame(width: 28, height: 28).background(.white.opacity(0.2), in: Circle())
                                        Text(Fmt.set(PerformedSet(s), unit: unit)).font(.body.weight(.semibold))
                                        Spacer()
                                        Image(systemName: s.id == target.editing?.id ? "pencil.circle.fill" : "checkmark.circle.fill")
                                            .foregroundStyle(s.id == target.editing?.id ? .white : DayTheme.up)
                                    }
                                }
                            }
                        }
                    }

                    Button(action: save) {
                        Text(target.editing == nil ? "Save Set" : "Update Set")
                    }
                    .buttonStyle(PillButtonStyle(filled: true, tint: theme.colors[1]))

                    if let editing = target.editing {
                        Button(role: .destructive) {
                            WorkoutStore.delete(editing, context: context)
                            Haptics.warning()
                            dismiss()
                        } label: {
                            Label("Delete this set", systemImage: "trash")
                        }
                        .buttonStyle(PillButtonStyle())
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(.white)
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline.weight(.bold))
                    .frame(width: 36, height: 36).background(.white.opacity(0.2), in: Circle())
            }
            .buttonStyle(.plain).foregroundStyle(.white).padding(16)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { typingWeight = false }
            }
        }
        .onAppear(perform: load)
    }

    private var step: Double { AppSettings.increment(for: exercise) }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(duration: 0.25)) { action() }
            Haptics.tap()
        } label: {
            Image(systemName: icon).font(.title2.weight(.black))
                .frame(width: 58, height: 58)
                .background(.white.opacity(0.2), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.4)))
        }
        .buttonStyle(.plain)
    }

    private var repsPicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(1...30, id: \.self) { n in
                        Button {
                            withAnimation(.spring(duration: 0.3, bounce: 0.4)) { reps = n }
                            Haptics.tap()
                        } label: {
                            Text("\(n)").font(.title3.weight(.black))
                                .frame(width: 50, height: 50)
                                .background(reps == n ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.15)), in: Circle())
                                .foregroundStyle(reps == n ? theme.colors[1] : .white)
                                .scaleEffect(reps == n ? 1.12 : 1)
                        }
                        .buttonStyle(.plain)
                        .id(n)
                    }
                }
                .padding(.vertical, 6).padding(.horizontal, 4)
            }
            .onAppear { proxy.scrollTo(reps, anchor: .center) }
            .onChange(of: loaded) { _, _ in proxy.scrollTo(reps, anchor: .center) }
        }
    }

    private func load() {
        guard !loaded else { return }
        if let e = target.editing {
            weight = e.weight
            reps = max(1, e.reps)
        } else if let prev = todaySets.last {
            weight = prev.weight
            reps = max(1, prev.reps)
        } else if let lastSets = last?.workSets, let first = lastSets.first {
            weight = last?.topSet?.weight ?? first.weight
            reps = max(1, first.reps)
        }
        loaded = true
    }

    private func save() {
        typingWeight = false
        let beat: Bool
        if let editing = target.editing {
            WorkoutStore.update(editing, weight: weight, reps: reps, context: context)
            beat = false
        } else {
            let lastBest = last?.topSet?.weight ?? 0
            let todayBestBefore = todaySets.map(\.weight).max() ?? 0
            let we = WorkoutStore.workoutExercise(for: exercise, routine: routine, context: context, now: day)
            WorkoutStore.addSet(to: we, weight: weight, reps: reps, context: context)
            // Celebrate the first set today that's heavier than last time.
            beat = last != nil && weight > lastBest && todayBestBefore <= lastBest
            if autoRest && Calendar.current.isDateInToday(day) {
                timer.start(seconds: WorkoutStore.defaultRest, exerciseName: exercise.name)
            }
            Haptics.setCompleted()
        }
        dismiss()
        onSaved(beat)
    }
}
