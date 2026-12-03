import SwiftUI
import SwiftData
import Charts

struct ProgressTabView: View {
    enum Section: String, CaseIterable, Identifiable {
        case charts = "Analytics", compare = "Compare", muscles = "Muscles", records = "Records"
        var id: String { rawValue }
    }

    @State private var section: Section = .charts

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $section) {
                    ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)

                switch section {
                case .charts: AnalyticsView()
                case .compare: WeeklyComparisonView()
                case .muscles: MuscleMapScreen()
                case .records: RecordsView()
                }
            }
            .background(Color.screenBackground)
            .navigationTitle("Progress")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { MetricDefinitionsView() } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel("How metrics are calculated")
                }
            }
        }
    }
}

// MARK: - Analytics dashboard

struct AnalyticsView: View {
    @Query(sort: \WorkoutSession.startedAt) private var sessions: [WorkoutSession]
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @Query(sort: \BodyMeasurement.date) private var measurements: [BodyMeasurement]
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @AppStorage(SettingsKey.weeklyTarget) private var weeklyTarget = 4
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2

    @State private var filter: DateRangeFilter = .quarter
    @State private var customStart = Calendar.current.date(byAdding: .month, value: -1, to: .now)!
    @State private var customEnd = Date.now
    @State private var selectedExerciseID: UUID?

    private var interval: DateInterval {
        DateRangePicker(filter: $filter, customStart: $customStart, customEnd: $customEnd).interval
    }

    var body: some View {
        let stats = TrainingStats(firstWeekday: firstWeekday)
        let inRange = sessions.filter { $0.isCompleted && interval.contains($0.startedAt) }
        let index = HistoryIndex(sessions: sessions)
        let logged = exercises.filter { !index.history(for: $0.id).isEmpty }

        ScrollView {
            VStack(spacing: 16) {
                DateRangePicker(filter: $filter, customStart: $customStart, customEnd: $customEnd)

                if inRange.isEmpty {
                    ContentUnavailableView("No workouts in this range", systemImage: "chart.bar.xaxis",
                                           description: Text("Complete a workout or widen the date range."))
                } else {
                    exerciseChart(index: index, logged: logged)
                    weeklyVolumeChart(inRange, stats: stats)
                    frequencyChart(inRange, stats: stats)
                    monthlyConsistency(inRange)
                    muscleDistribution(inRange, stats: stats)
                }
                bodyWeightChart
            }
            .padding()
        }
        .onAppear {
            if selectedExerciseID == nil {
                selectedExerciseID = logged.max { index.history(for: $0.id).count < index.history(for: $1.id).count }?.id
            }
        }
    }

    // MARK: Exercise progression

    @ViewBuilder
    private func exerciseChart(index: HistoryIndex, logged: [Exercise]) -> some View {
        Card {
            HStack {
                SectionTitle(title: "Exercise progress")
                Spacer()
                Picker("Exercise", selection: $selectedExerciseID) {
                    ForEach(logged) { Text($0.name).tag(Optional($0.id)) }
                }
                .pickerStyle(.menu)
            }
            if let id = selectedExerciseID, let ex = exercises.first(where: { $0.id == id }) {
                let points = index.history(for: id).filter { interval.contains($0.date) }
                if points.isEmpty {
                    Text("No sessions for \(ex.name) in this range.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    ExerciseProgressChart(points: points, kind: ex.kind, unit: unit)
                    NavigationLink { ExerciseDetailView(exercise: ex) } label: {
                        Label("All \(index.history(for: id).count) sessions", systemImage: "list.bullet.rectangle")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            } else {
                Text("Log a workout to see exercise progress.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Weekly volume

    private func weeklyVolumeChart(_ list: [WorkoutSession], stats: TrainingStats) -> some View {
        let grouped = Dictionary(grouping: list) { stats.weekStart($0.startedAt) }
        let data = grouped.map { (week: $0.key, volume: stats.volume(of: $0.value)) }.sorted { $0.week < $1.week }
        return Card {
            SectionTitle(title: "Weekly volume", trailing: unit.symbol)
            Chart(data, id: \.week) { item in
                BarMark(x: .value("Week", item.week, unit: .weekOfYear), y: .value("Volume", item.volume))
                    .foregroundStyle(Color.accentColor.gradient)
                    .cornerRadius(4)
            }
            .frame(height: 180)
        }
    }

    // MARK: Frequency

    private func frequencyChart(_ list: [WorkoutSession], stats: TrainingStats) -> some View {
        let grouped = Dictionary(grouping: list) { stats.weekStart($0.startedAt) }
        let data = grouped.map { (week: $0.key, count: $0.value.count) }.sorted { $0.week < $1.week }
        return Card {
            SectionTitle(title: "Workouts per week", trailing: "Target \(weeklyTarget)")
            Chart {
                ForEach(data, id: \.week) { item in
                    BarMark(x: .value("Week", item.week, unit: .weekOfYear), y: .value("Workouts", item.count))
                        .foregroundStyle(item.count >= weeklyTarget ? Color.green.gradient : Color.gray.gradient)
                        .cornerRadius(4)
                }
                RuleMark(y: .value("Target", weeklyTarget))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                    .foregroundStyle(.secondary)
            }
            .frame(height: 160)
        }
    }

    // MARK: Monthly consistency

    private func monthlyConsistency(_ list: [WorkoutSession]) -> some View {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: list) { cal.dateInterval(of: .month, for: $0.startedAt)!.start }
        let data = grouped.map { month, items -> (month: Date, pct: Double, count: Int) in
            let days = Double(cal.range(of: .day, in: .month, for: month)?.count ?? 30)
            let target = Double(weeklyTarget) * days / 7
            return (month, min(100, Double(items.count) / max(1, target) * 100), items.count)
        }.sorted { $0.month < $1.month }
        return Card {
            SectionTitle(title: "Monthly consistency", trailing: "% of target")
            Chart(data, id: \.month) { item in
                BarMark(x: .value("Month", item.month, unit: .month), y: .value("Consistency", item.pct))
                    .foregroundStyle(Color.teal.gradient)
                    .annotation(position: .top) {
                        Text("\(item.count)").font(.caption2).foregroundStyle(.secondary)
                    }
            }
            .chartYScale(domain: 0...110)
            .frame(height: 160)
        }
    }

    // MARK: Muscle distribution

    private func muscleDistribution(_ list: [WorkoutSession], stats: TrainingStats) -> some View {
        let counts = stats.muscleSetCounts(list).sorted { $0.value > $1.value }
        return Card {
            SectionTitle(title: "Muscle group distribution", trailing: "working sets")
            Chart(counts, id: \.key) { item in
                BarMark(x: .value("Sets", item.value), y: .value("Muscle", item.key.displayName))
                    .foregroundStyle(Color.indigo.gradient)
                    .annotation(position: .trailing) {
                        Text(Fmt.number(item.value)).font(.caption2).foregroundStyle(.secondary)
                    }
            }
            .frame(height: CGFloat(max(1, counts.count)) * 26 + 20)
            Text("Primary muscle counts 1 per set, secondary muscles 0.5.").font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: Body weight

    @ViewBuilder
    private var bodyWeightChart: some View {
        let points = measurements.filter { $0.bodyWeight != nil && interval.contains($0.date) }
        if !points.isEmpty {
            Card {
                SectionTitle(title: "Body weight", trailing: unit.symbol)
                Chart {
                    ForEach(points) { m in
                        LineMark(x: .value("Date", m.date), y: .value("Weight", m.bodyWeight ?? 0))
                            .interpolationMethod(.catmullRom)
                        PointMark(x: .value("Date", m.date), y: .value("Weight", m.bodyWeight ?? 0))
                    }
                    let target = UserDefaults.standard.double(forKey: "targetBodyWeight")
                    if target > 0 {
                        RuleMark(y: .value("Target", target))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("Target").font(.caption2).foregroundStyle(.secondary)
                            }
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 180)
            }
        }
    }
}

// MARK: - Per-exercise chart (shared with exercise detail)

struct ExerciseProgressChart: View {
    enum Metric: String, CaseIterable, Identifiable {
        case topWeight = "Top set", oneRepMax = "Est. 1RM", volume = "Volume", reps = "Reps", hold = "Hold"
        var id: String { rawValue }
    }

    let points: [ExercisePerformance]
    let kind: ExerciseKind
    let unit: WeightUnit
    @State private var metric: Metric = .topWeight
    @State private var selected: Date?

    private var metrics: [Metric] {
        switch kind {
        case .weighted: [.topWeight, .oneRepMax, .volume]
        case .bodyweight: [.reps, .topWeight]
        case .assisted: [.topWeight, .reps]
        case .duration: [.hold]
        }
    }

    private func value(_ p: ExercisePerformance) -> Double? {
        switch metric {
        case .topWeight: p.topSet?.weight
        case .oneRepMax: p.estimatedOneRepMax
        case .volume: p.volume
        case .reps: Double(p.workSets.map(\.reps).max() ?? 0)
        case .hold: Double(p.longestHold)
        }
    }

    var body: some View {
        let active = metrics.contains(metric) ? metric : metrics[0]
        VStack(alignment: .leading, spacing: 8) {
            if metrics.count > 1 {
                Picker("Metric", selection: $metric) {
                    ForEach(metrics) { Text(label($0)).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            let data = points.compactMap { p in value(p).map { (date: p.date, value: $0, perf: p) } }
            Chart {
                ForEach(data, id: \.perf.id) { item in
                    LineMark(x: .value("Date", item.date), y: .value(active.rawValue, item.value))
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Date", item.date), y: .value(active.rawValue, item.value))
                        .symbolSize(30)
                }
                if let selected, let nearest = data.min(by: { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }) {
                    RuleMark(x: .value("Selected", nearest.date))
                        .foregroundStyle(.secondary.opacity(0.4))
                        .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                            VStack(spacing: 2) {
                                Text(nearest.date.formatted(date: .abbreviated, time: .omitted)).font(.caption2)
                                Text(format(nearest.value, active)).font(.caption.weight(.bold))
                                if let top = nearest.perf.topSet {
                                    Text(Fmt.set(top, kind: kind, unit: unit)).font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            .padding(6)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                        }
                }
            }
            .chartXSelection(value: $selected)
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 200)
            .onAppear { if !metrics.contains(metric) { metric = metrics[0] } }
            if active == .oneRepMax {
                Text("Estimated with the Epley formula from sets of 12 reps or fewer. It's an estimate, not a tested max.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func label(_ m: Metric) -> String {
        kind == .assisted && m == .topWeight ? "Assistance" : m.rawValue
    }

    private func format(_ v: Double, _ m: Metric) -> String {
        switch m {
        case .reps: "\(Int(v)) reps"
        case .hold: Fmt.seconds(Int(v))
        case .volume: Fmt.volume(v, unit)
        default: Fmt.weight(v, unit)
        }
    }
}

// MARK: - Records

struct RecordsView: View {
    @Query(sort: \WorkoutSession.startedAt) private var sessions: [WorkoutSession]
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @AppStorage(SettingsKey.weeklyTarget) private var weeklyTarget = 4
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2

    var body: some View {
        let completed = sessions.filter(\.isCompleted)
        let index = HistoryIndex(sessions: completed)
        let events = index.byExercise.values.flatMap { PRDetector.events(for: $0) }.sorted { $0.date > $1.date }
        let streak = TrainingStats(firstWeekday: firstWeekday).weekStreak(completed, target: weeklyTarget)
        let bests: [(String, ExerciseKind, PersonalBests)] = index.byExercise.values.compactMap { h in
            guard let first = h.first else { return nil }
            return (h.last?.exerciseName ?? first.exerciseName, first.kind, PRDetector.bests(for: h))
        }.sorted { $0.0 < $1.0 }

        List {
            Section("Consistency") {
                LabeledContent("Current week streak", value: "\(streak.current) weeks")
                LabeledContent("Longest week streak", value: "\(streak.longest) weeks")
            }
            if !events.isEmpty {
                Section("Record history") {
                    Chart(events) { e in
                        PointMark(x: .value("Date", e.date, unit: .day), y: .value("Exercise", e.exerciseName))
                            .foregroundStyle(Color.record)
                    }
                    .frame(height: CGFloat(Set(events.map(\.exerciseName)).count) * 24 + 40)
                    ForEach(events.prefix(50)) { e in
                        let t = e.describe(unit: unit)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(e.exerciseName).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(e.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                            }
                            Text("\(e.kind.displayName): \(t.previous) → \(t.new)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Personal bests") {
                if bests.isEmpty { Text("Complete workouts to set your first records.").foregroundStyle(.secondary) }
                ForEach(bests, id: \.0) { name, kind, b in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(.subheadline.weight(.semibold))
                        Group {
                            switch kind {
                            case .weighted:
                                Text("Heaviest \(Fmt.weight(b.heaviest ?? 0, unit)) · Est. 1RM \(b.oneRepMax.map { Fmt.weight($0, unit) } ?? "—") · Best volume \(Fmt.volume(b.volume ?? 0, unit))")
                            case .bodyweight:
                                Text("Most reps \(b.mostReps ?? 0)" + ((b.heaviest ?? 0) > 0 ? " · Heaviest added \(Fmt.weight(b.heaviest ?? 0, unit))" : ""))
                            case .assisted:
                                Text("Least assistance \(Fmt.weight(b.leastAssistance ?? 0, unit)) · Most reps \(b.mostReps ?? 0)")
                            case .duration:
                                Text("Longest hold \(Fmt.seconds(b.longestHold ?? 0))")
                            }
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
    }
}

// MARK: - Metric definitions

struct MetricDefinitionsView: View {
    var body: some View {
        List {
            def("Training volume", "Sum of weight × reps over completed working and drop sets of weighted exercises. Warm-ups are excluded. Bodyweight, assisted and timed exercises have no comparable external load, so they're not included rather than misreported.")
            def("Estimated 1RM", "Epley formula: weight × (1 + reps ÷ 30), computed only for weighted sets of 1–12 reps. It is an estimate of your one-rep max, not a tested value.")
            def("Top set", "The heaviest completed working set (ties broken by reps). For assisted exercises, the set with the least assistance. For timed exercises, the longest hold.")
            def("Working sets", "Completed sets marked Working or Drop. Warm-ups never count.")
            def("Week streak", "Consecutive weeks in which you completed at least your weekly workout target. The current week extends the streak once the target is reached and never breaks it while in progress.")
            def("Muscle distribution", "Each completed working set adds 1 to its exercise's primary muscle and 0.5 to each secondary muscle. It describes what you trained — it does not measure recovery or growth.")
            def("Personal records", "Derived from your full history every time, so editing or deleting a workout recalculates them. Your first session of an exercise sets the baseline and isn't celebrated as a record.")
            def("Percent change", "Shown only when both periods have data and the earlier value is above zero. Decreases are shown in orange, not red — they may be an intentional deload.")
            def("Recommendations", "Rule-based: all working sets at the top of your rep range → small increase; within range → add reps; below range twice → step back; reported pain, very hard effort or RPE ≥ 9.5 → no increase. Never applied without your tap. Not medical advice.")
        }
        .navigationTitle("How metrics work")
    }

    private func def(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(text).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
