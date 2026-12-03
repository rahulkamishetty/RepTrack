import SwiftUI
import SwiftData

struct WeeklyComparisonView: View {
    @Query(sort: \WorkoutSession.startedAt) private var sessions: [WorkoutSession]
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2

    @State private var weekA = Calendar.current.date(byAdding: .weekOfYear, value: -1, to: .now)!
    @State private var weekB = Date.now
    @State private var metric: Metric = .weight

    enum Metric: String, CaseIterable, Identifiable {
        case weight = "Weight", reps = "Reps", volume = "Volume", strength = "Est. 1RM"
        var id: String { rawValue }
    }

    var body: some View {
        let stats = TrainingStats(firstWeekday: firstWeekday)
        let completed = sessions.filter(\.isCompleted)
        let index = HistoryIndex(sessions: completed)
        let records = index.byExercise.values.flatMap { PRDetector.events(for: $0) }
        let a = stats.summary(of: completed, week: weekA, records: records)
        let b = stats.summary(of: completed, week: weekB, records: records)
        let rows = stats.compare(completed, weekA: weekA, weekB: weekB)

        ScrollView {
            VStack(spacing: 16) {
                Card {
                    HStack {
                        weekPicker("Earlier", $weekA, stats: stats)
                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                        weekPicker("Later", $weekB, stats: stats)
                    }
                    HStack {
                        Button("Last week vs this week") {
                            weekA = stats.shiftWeek(.now, by: -1); weekB = .now
                        }
                        .font(.caption)
                        Spacer()
                    }
                }

                summaryGrid(a, b)

                Card {
                    SectionTitle(title: "Exercises")
                    Picker("Metric", selection: $metric) {
                        ForEach(Metric.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if rows.isEmpty {
                        Text("No exercises logged in either week.").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 10) {
                            GridRow {
                                Text("Exercise")
                                Text(short(weekA, stats)).gridColumnAlignment(.trailing)
                                Text(short(weekB, stats)).gridColumnAlignment(.trailing)
                                Text("Change").gridColumnAlignment(.trailing)
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            Divider()
                            ForEach(rows) { row in
                                GridRow {
                                    Text(row.name).font(.subheadline).lineLimit(2)
                                    Text(cell(row.a, row.kind)).font(.caption.monospacedDigit())
                                    Text(cell(row.b, row.kind)).font(.caption.monospacedDigit().weight(.semibold))
                                    change(row)
                                }
                            }
                        }
                    }
                    Text("Decreases are shown in orange, not as failures — a lighter week can be a planned deload. Changes are only calculated when both weeks have data.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .padding()
        }
    }

    // MARK: - Pieces

    private func weekPicker(_ title: String, _ date: Binding<Date>, stats: TrainingStats) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            DatePicker(title, selection: date, in: ...Date.now, displayedComponents: .date)
                .labelsHidden()
            Text(range(date.wrappedValue, stats)).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryGrid(_ a: TrainingStats.WeekSummary, _ b: TrainingStats.WeekSummary) -> some View {
        Card {
            SectionTitle(title: "Week overview")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("")
                    Text("Earlier").gridColumnAlignment(.trailing)
                    Text("Later").gridColumnAlignment(.trailing)
                    Text("").gridColumnAlignment(.trailing)
                }
                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                summaryRow("Workouts", "\(a.workouts)", "\(b.workouts)", Double(a.workouts), Double(b.workouts))
                summaryRow("Working sets", "\(a.workingSets)", "\(b.workingSets)", Double(a.workingSets), Double(b.workingSets))
                summaryRow("Volume", Fmt.volume(a.volume, unit), Fmt.volume(b.volume, unit), a.volume, b.volume)
                summaryRow("Time trained", Fmt.shortDuration(a.totalDuration), Fmt.shortDuration(b.totalDuration), a.totalDuration, b.totalDuration)
                summaryRow("Records", "\(a.records.count)", "\(b.records.count)", nil, nil)
            }
            .font(.subheadline)
            if !b.muscles.isEmpty || !a.muscles.isEmpty {
                Divider()
                Text("Muscles — earlier: \(names(a.muscles))").font(.caption).foregroundStyle(.secondary)
                Text("Muscles — later: \(names(b.muscles))").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func summaryRow(_ title: String, _ a: String, _ b: String, _ va: Double?, _ vb: Double?) -> some View {
        GridRow {
            Text(title)
            Text(a).monospacedDigit()
            Text(b).monospacedDigit().fontWeight(.semibold)
            if va != nil { ChangeBadge(percent: StrengthMath.percentChange(from: va, to: vb)) } else { Text("") }
        }
    }

    private func cell(_ w: TrainingStats.ExerciseWeek?, _ kind: ExerciseKind) -> String {
        guard let w else { return "—" }
        switch metric {
        case .weight: return w.topSet.map { Fmt.set($0, kind: kind, unit: unit) } ?? "—"
        case .reps: return "\(w.totalReps) reps / \(w.workSets) sets"
        case .volume: return kind.supportsVolumeAndOneRepMax ? Fmt.volume(w.volume, unit) : "n/a"
        case .strength: return w.oneRepMax.map { Fmt.weight($0, unit) } ?? "n/a"
        }
    }

    @ViewBuilder
    private func change(_ row: TrainingStats.ComparisonRow) -> some View {
        if row.a == nil {
            Text("New").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        } else if row.b == nil {
            Text("Not done").font(.caption).foregroundStyle(.secondary)
        } else {
            switch metric {
            case .weight: ChangeBadge(percent: row.weightChange)
            case .volume: ChangeBadge(percent: row.volumeChange, missingText: "n/a")
            case .strength: ChangeBadge(percent: row.oneRepMaxChange, missingText: "n/a")
            case .reps:
                let d = row.repsChange ?? 0
                Text(d == 0 ? "±0" : (d > 0 ? "+\(d)" : "\(d)"))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(d > 0 ? Color.improve : d < 0 ? Color.decrease : .secondary)
            }
        }
    }

    private func names(_ m: [MuscleGroup: Double]) -> String {
        m.isEmpty ? "none" : m.sorted { $0.value > $1.value }.map(\.key.displayName).joined(separator: ", ")
    }

    private func short(_ d: Date, _ stats: TrainingStats) -> String {
        stats.weekStart(d).formatted(.dateTime.month(.abbreviated).day())
    }

    private func range(_ d: Date, _ stats: TrainingStats) -> String {
        let i = stats.weekInterval(containing: d)
        let end = i.end.addingTimeInterval(-1)
        return "\(i.start.formatted(.dateTime.month(.abbreviated).day())) – \(end.formatted(.dateTime.month(.abbreviated).day()))"
    }
}
