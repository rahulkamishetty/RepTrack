import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \ScheduleEntry.weekday) private var schedule: [ScheduleEntry]
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @AppStorage(SettingsKey.weeklyTarget) private var weeklyTarget = 4
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2
    @AppStorage(SettingsKey.userName) private var userName = ""

    private var stats: TrainingStats { TrainingStats(firstWeekday: firstWeekday) }
    private var completed: [WorkoutSession] { sessions.filter(\.isCompleted) }

    var body: some View {
        let stats = stats
        let records = allRecords
        let thisWeek = stats.summary(of: completed, week: .now, records: records)
        let lastWeek = stats.summary(of: completed, week: stats.shiftWeek(.now, by: -1), records: records)
        let streak = stats.weekStreak(completed, target: weeklyTarget)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    todayCard
                    WeekCalendarStrip(stats: stats, sessions: completed, schedule: schedule)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        StatTile(title: "Week streak", value: "\(streak.current)",
                                 detail: "Longest: \(streak.longest) · weeks hitting \(weeklyTarget)+ workouts",
                                 symbol: "flame.fill", tint: .orange)
                        StatTile(title: "This week", value: "\(thisWeek.workouts)/\(weeklyTarget)",
                                 detail: thisWeek.workouts >= weeklyTarget ? "Target reached 🎯" : "\(max(0, weeklyTarget - thisWeek.workouts)) to go",
                                 symbol: "checkmark.circle.fill", tint: .green)
                        StatTile(title: "Volume this week", value: Fmt.volume(thisWeek.volume, unit),
                                 detail: volumeComparison(thisWeek.volume, lastWeek.volume),
                                 symbol: "scalemass.fill", tint: .blue)
                        StatTile(title: "Working sets", value: "\(thisWeek.workingSets)",
                                 detail: "Last week: \(lastWeek.workingSets)",
                                 symbol: "square.stack.3d.up.fill", tint: .purple)
                    }

                    if !thisWeek.muscles.isEmpty {
                        Card {
                            SectionTitle(title: "Muscles trained this week")
                            MuscleChips(muscles: thisWeek.muscles.sorted { $0.value > $1.value }.map(\.key))
                        }
                    }

                    if !records.isEmpty { recentRecords(records) }
                    if let last = completed.first { lastWorkoutCard(last) }
                }
                .padding()
            }
            .background(Color.screenBackground)
            .navigationTitle(greeting)
        }
    }

    // MARK: - Sections

    private var todayRoutine: Routine? {
        let weekday = Calendar.current.component(.weekday, from: .now)
        return schedule.first { $0.weekday == weekday }?.routine
    }

    private var doneToday: Bool {
        completed.contains { Calendar.current.isDateInToday($0.startedAt) }
    }

    /// Next scheduled routine after today (for the "Up next" hint).
    private var upcoming: (Date, Routine)? {
        let cal = Calendar.current
        for offset in 1...7 {
            guard let day = cal.date(byAdding: .day, value: offset, to: .now) else { continue }
            let wd = cal.component(.weekday, from: day)
            if let r = schedule.first(where: { $0.weekday == wd })?.routine { return (day, r) }
        }
        return nil
    }

    private var todayCard: some View {
        Card(padding: 20) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TODAY").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    Text(todayRoutine?.name ?? "Rest day")
                        .font(.title.weight(.bold))
                    if let r = todayRoutine {
                        Text("\(r.orderedExercises.count) exercises · \(r.muscleGroups.map(\.displayName).joined(separator: ", "))")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text("Recovery is part of training. You can still log a workout.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if doneToday {
                    Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(.green)
                }
            }

            if appState.activeSession != nil {
                Button { appState.isWorkoutPresented = true } label: {
                    Label("Resume Workout", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                Button { appState.start(routine: todayRoutine, context: context) } label: {
                    Label(todayRoutine == nil ? "Start Empty Workout" : "Start Workout", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            if let (day, routine) = upcoming {
                Divider()
                HStack {
                    Image(systemName: "arrow.forward.circle").foregroundStyle(.secondary)
                    Text("Up next: ").foregroundStyle(.secondary) + Text(routine.name).bold()
                    Spacer()
                    Text(day.formatted(.dateTime.weekday(.wide))).foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
        }
    }

    private func recentRecords(_ records: [PersonalRecordEvent]) -> some View {
        Card {
            SectionTitle(title: "Recent personal records")
            ForEach(records.sorted { $0.date > $1.date }.prefix(4)) { pr in
                let text = pr.describe(unit: unit)
                HStack {
                    Image(systemName: "trophy.fill").foregroundStyle(Color.record)
                    VStack(alignment: .leading) {
                        Text(pr.exerciseName).font(.subheadline.weight(.semibold))
                        Text("\(pr.kind.displayName): \(text.previous) → \(text.new)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(pr.date.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func lastWorkoutCard(_ s: WorkoutSession) -> some View {
        NavigationLink {
            WorkoutDetailView(session: s)
        } label: {
            Card {
                SectionTitle(title: "Last workout", trailing: s.startedAt.formatted(.relative(presentation: .named)))
                Text(s.name).font(.headline)
                HStack(spacing: 16) {
                    Label(Fmt.shortDuration(s.duration()), systemImage: "clock")
                    Label("\(s.orderedExercises.filter { !$0.isSkipped }.count) exercises", systemImage: "list.bullet")
                    Label(Fmt.volume(stats.volume(of: [s]), unit), systemImage: "scalemass")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private var allRecords: [PersonalRecordEvent] {
        let index = HistoryIndex(sessions: completed)
        return index.byExercise.values.flatMap { PRDetector.events(for: $0) }
    }

    private func volumeComparison(_ now: Double, _ before: Double) -> String {
        guard let p = StrengthMath.percentChange(from: before, to: now) else {
            return before == 0 ? "No volume last week" : "—"
        }
        return "\(Fmt.percent(p)) vs last week"
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        let part = hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
        return userName.isEmpty ? part : "\(part), \(userName)"
    }
}

// MARK: - Weekly calendar

struct WeekCalendarStrip: View {
    let stats: TrainingStats
    let sessions: [WorkoutSession]
    let schedule: [ScheduleEntry]

    var body: some View {
        let cal = stats.calendar
        Card {
            SectionTitle(title: "This week")
            HStack(spacing: 6) {
                ForEach(stats.days(ofWeekContaining: .now), id: \.self) { day in
                    let wd = cal.component(.weekday, from: day)
                    let routine = schedule.first { $0.weekday == wd }?.routine
                    let done = sessions.filter { cal.isDate($0.startedAt, inSameDayAs: day) }
                    let isToday = cal.isDateInToday(day)
                    let isPast = day < cal.startOfDay(for: .now)

                    VStack(spacing: 6) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        ZStack {
                            Circle()
                                .fill(fill(done: !done.isEmpty, scheduled: routine != nil, past: isPast))
                            if !done.isEmpty {
                                Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(.white)
                            } else {
                                Text(day.formatted(.dateTime.day())).font(.caption.weight(.semibold))
                            }
                        }
                        .frame(width: 34, height: 34)
                        .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: isToday ? 2 : 0))
                        Text(label(done: done, routine: routine))
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .frame(height: 22, alignment: .top)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))): \(accessibility(done: done, routine: routine, past: isPast))")
                }
            }
        }
    }

    private func fill(done: Bool, scheduled: Bool, past: Bool) -> Color {
        if done { return .green }
        if scheduled { return past ? Color.decrease.opacity(0.18) : Color.accentColor.opacity(0.18) }
        return Color.fieldBackground
    }

    private func label(done: [WorkoutSession], routine: Routine?) -> String {
        if let s = done.first { return s.name }
        return routine?.name ?? "Rest"
    }

    private func accessibility(done: [WorkoutSession], routine: Routine?, past: Bool) -> String {
        if let s = done.first { return "\(s.name), completed" }
        guard let routine else { return "Rest" }
        return past ? "\(routine.name), missed" : "\(routine.name), scheduled"
    }
}
