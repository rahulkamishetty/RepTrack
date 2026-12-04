import SwiftUI
import SwiftData

/// What the log sheet is for: a new set, or editing one already logged.
struct LogTarget: Identifiable {
    let id = UUID()
    let exercise: Exercise
    var editing: SetLog?
}

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutSession.startedAt) private var sessions: [WorkoutSession]
    @Query private var schedule: [ScheduleEntry]
    @AppStorage(SettingsKey.weightUnit) private var unitRaw = WeightUnit.lbs.rawValue
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2

    @State private var selectedDay = Calendar.current.startOfDay(for: .now)
    @State private var logTarget: LogTarget?
    @State private var showEdit = false
    @State private var confetti = 0

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .lbs }
    private var stats: TrainingStats { TrainingStats(firstWeekday: firstWeekday) }
    private var isToday: Bool { Calendar.current.isDateInToday(selectedDay) }
    private var isFuture: Bool { selectedDay > Calendar.current.startOfDay(for: .now) }

    var body: some View {
        let session = WorkoutStore.session(on: selectedDay, in: sessions)
        let routine = WorkoutStore.todayRoutine(session: session, schedule: schedule, now: selectedDay)
        let history = HistoryIndex(sessions: sessions)
        let items = WorkoutStore.items(session: session, routine: routine, history: history, now: selectedDay)
        let dayName = routine?.name ?? (items.isEmpty ? nil : session?.name)
        let theme = DayTheme.for(dayName)

        ZStack {
            AnimatedBackground(theme: theme)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    weekStrip
                    header(dayName: dayName, routine: routine, items: items, history: history)
                    if items.isEmpty {
                        emptyCard(isRest: dayName == nil)
                    } else {
                        ForEach(items) { item in
                            ExerciseCard(item: item,
                                         last: WorkoutStore.lastTime(item.exercise, history: history, now: selectedDay),
                                         unit: unit, canLog: !isFuture) { target in
                                logTarget = target
                            }
                            .transition(.asymmetric(insertion: .scale(scale: 0.95).combined(with: .opacity), removal: .opacity))
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 190)
                .animation(.spring(duration: 0.45), value: items.map(\.id))
            }
            .scrollIndicators(.hidden)
            ConfettiBurst(trigger: confetti)
        }
        .sheet(item: $logTarget) { target in
            LogSetSheet(target: target, routine: routine, day: selectedDay, theme: theme, history: history) { beatLastTime in
                if beatLastTime {
                    confetti += 1
                    Haptics.success()
                }
            }
            .presentationDetents([.large])
            .presentationCornerRadius(32)
        }
        .sheet(isPresented: $showEdit) {
            EditDayView(day: selectedDay)
                .presentationCornerRadius(32)
        }
        .onChange(of: Calendar.current.startOfDay(for: .now)) { _, today in selectedDay = today }
    }

    // MARK: - Week strip

    private var weekStrip: some View {
        HStack(spacing: 0) {
            ForEach(stats.days(ofWeekContaining: .now), id: \.self) { day in
                let s = WorkoutStore.session(on: day, in: sessions)
                let trained = s?.orderedExercises.contains { !$0.orderedSets.filter(\.isCompleted).isEmpty } ?? false
                let name = s?.routine?.name ?? WorkoutStore.scheduledRoutine(on: day, schedule: schedule)?.name
                let selected = Calendar.current.isDate(day, inSameDayAs: selectedDay)
                Button {
                    withAnimation(.spring(duration: 0.4)) { selectedDay = Calendar.current.startOfDay(for: day) }
                    Haptics.tap()
                } label: {
                    VStack(spacing: 6) {
                        Text(day.formatted(.dateTime.weekday(.narrow))).font(.caption.weight(.heavy)).opacity(0.8)
                        ZStack {
                            Circle().fill(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.18)))
                            if trained {
                                Image(systemName: "checkmark").font(.subheadline.weight(.black))
                                    .foregroundStyle(selected ? DayTheme.for(name).colors[1] : .white)
                            } else if selected {
                                Image(systemName: DayTheme.for(name).symbol).font(.subheadline.weight(.bold))
                                    .foregroundStyle(DayTheme.for(name).colors[1])
                            }
                            if Calendar.current.isDateInToday(day) && !selected {
                                Circle().strokeBorder(.white, lineWidth: 2)
                            }
                        }
                        .frame(width: 36, height: 36)
                        .scaleEffect(selected ? 1.1 : 1)
                        Text(name ?? "Rest").font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            .opacity(0.85)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 6)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    // MARK: - Header

    private func header(dayName: String?, routine: Routine?, items: [TodayItem], history: HistoryIndex) -> some View {
        let heavier = items.filter { item in
            guard let today = StrengthMath.topSet(of: item.sets.map(PerformedSet.init)),
                  let last = WorkoutStore.lastTime(item.exercise, history: history, now: selectedDay)?.topSet else { return false }
            return today.weight > last.weight
        }.count
        let eyebrow = isToday ? "Today · " + selectedDay.formatted(.dateTime.weekday(.wide))
            : selectedDay.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        var subtitle = "\(items.count) exercise\(items.count == 1 ? "" : "s")"
        if let muscles = routine?.muscleGroups, !muscles.isEmpty { subtitle = muscles.joinedNames + "\n" + subtitle }
        if heavier > 0 { subtitle += " · \(heavier) heavier than last time 🔥" }

        return HStack(alignment: .center) {
            ScreenHeader(eyebrow: eyebrow, title: dayName.map(Self.dayTitle) ?? "Rest Day",
                         subtitle: items.isEmpty ? nil : subtitle)
            Spacer(minLength: 8)
            if !isFuture {
                Button { showEdit = true } label: {
                    Label("Edit", systemImage: "pencil").font(.subheadline.weight(.heavy))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(.white.opacity(0.22), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.4)))
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.spring(duration: 0.4), value: dayName)
    }

    /// "Chest" → "Chest Day"; names that already say "day" stay as they are.
    static func dayTitle(_ name: String) -> String {
        name.lowercased().hasSuffix("day") ? name : name + " Day"
    }

    private func emptyCard(isRest: Bool) -> some View {
        GlassCard(padding: 22) {
            VStack(alignment: .leading, spacing: 12) {
                Text(isRest ? "😴  Rest & recover" : "No exercises yet").font(.title2.weight(.black))
                Text(isRest ? "Nothing planned for this day. Want to train anyway? Pick a day like Chest or Back."
                     : "Add the exercises you're doing today.")
                    .font(.subheadline.weight(.semibold)).opacity(0.85)
                if !isFuture {
                    Button { showEdit = true } label: {
                        Label(isRest ? "Train anyway" : "Add exercises", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(PillButtonStyle())
                }
            }
        }
    }
}

// MARK: - Exercise card

struct ExerciseCard: View {
    let item: TodayItem
    let last: ExercisePerformance?
    let unit: WeightUnit
    let canLog: Bool
    let onLog: (LogTarget) -> Void

    private let chipWidth: CGFloat = 58

    var body: some View {
        let todaySets = item.sets
        let todayBest = StrengthMath.topSet(of: todaySets.map(PerformedSet.init))
        let lastSets = last?.workSets ?? []
        let slots = max(item.plannedSets, lastSets.count) - todaySets.count

        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.exercise.name).font(.title3.weight(.heavy)).lineLimit(2)
                    Spacer()
                    if let todayBest, let lastBest = last?.topSet {
                        ChangeChip(delta: todayBest.weight > 0 || lastBest.weight > 0
                                   ? todayBest.weight - lastBest.weight : Double(todayBest.reps - lastBest.reps),
                                   suffix: todayBest.weight > 0 || lastBest.weight > 0 ? unit.symbol : "reps")
                    } else if last == nil {
                        Text("NEW").font(.caption2.weight(.heavy)).tracking(1.5)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.white.opacity(0.2), in: Capsule())
                    }
                }
                .animation(.spring(duration: 0.4), value: todayBest)

                if !lastSets.isEmpty {
                    row(label: last.map(lastLabel) ?? "Last time") {
                        ForEach(Array(lastSets.enumerated()), id: \.offset) { _, s in
                            chip(weight: s.weight, reps: s.reps, faded: true)
                        }
                    }
                }
                row(label: "Today", bold: true) {
                    ForEach(todaySets) { s in
                        Button { onLog(LogTarget(exercise: item.exercise, editing: s)) } label: {
                            chip(weight: s.weight, reps: s.reps, faded: false)
                        }
                        .buttonStyle(.plain)
                        .transition(.scale.combined(with: .opacity))
                    }
                    if canLog {
                        ForEach(0..<max(1, slots), id: \.self) { _ in
                            Button { onLog(LogTarget(exercise: item.exercise)) } label: {
                                Image(systemName: "plus").font(.headline.weight(.bold))
                                    .frame(width: chipWidth, height: 50)
                                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5])).opacity(0.7))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.35), value: todaySets.map(\.id))
    }

    private func lastLabel(_ p: ExercisePerformance) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: p.date),
                                                   to: Calendar.current.startOfDay(for: .now)).day ?? 0
        return (6...8).contains(days) ? "Last week" : p.date.formatted(.dateTime.month(.abbreviated).day())
    }

    private func row<C: View>(label: String, bold: Bool = false, @ViewBuilder content: () -> C) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(label).font(bold ? .subheadline.weight(.heavy) : .subheadline.weight(.semibold))
                .opacity(bold ? 1 : 0.75)
                .frame(width: 78, alignment: .leading)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { content() }.padding(.vertical, 2)
            }
        }
    }

    private func chip(weight: Double, reps: Int, faded: Bool) -> some View {
        VStack(spacing: 0) {
            Text(Fmt.load(weight)).font(.system(size: faded ? 17 : 19, weight: faded ? .semibold : .black, design: .rounded))
                .minimumScaleFactor(0.6).lineLimit(1)
            Text("×\(reps)").font(.system(size: 11, weight: .bold)).opacity(0.8)
        }
        .frame(width: chipWidth, height: 50)
        .background(.white.opacity(faded ? 0.1 : 0.28), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .opacity(faded ? 0.85 : 1)
    }
}
