import SwiftUI
import SwiftData

/// Original vector body map, drawn entirely with SwiftUI shapes (no third-party artwork).
/// Coordinates are in a 100 × 220 design space and scaled to fit.
struct MuscleMapView: View {
    enum Side { case front, back }

    let side: Side
    /// Working sets per muscle; drives the colour intensity.
    let counts: [MuscleGroup: Double]
    var selected: MuscleGroup?
    var onTap: (MuscleGroup) -> Void

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / 100, geo.size.height / 220)
            let offsetX = (geo.size.width - 100 * scale) / 2
            ZStack(alignment: .topLeading) {
                ForEach(Array(silhouette.enumerated()), id: \.offset) { _, part in
                    part.path(scale: scale)
                        .fill(Color.fieldBackground)
                }
                ForEach(Array(regions.enumerated()), id: \.offset) { _, region in
                    region.shape.path(scale: scale)
                        .fill(fill(region.muscle))
                        .overlay(region.shape.path(scale: scale)
                            .stroke(selected == region.muscle ? Color.primary : Color.clear, lineWidth: 1.5))
                        .contentShape(region.shape.path(scale: scale))
                        .onTapGesture { onTap(region.muscle) }
                        .accessibilityElement()
                        .accessibilityLabel("\(region.muscle.displayName), \(Fmt.number(counts[region.muscle] ?? 0)) sets this week")
                        .accessibilityAddTraits(.isButton)
                }
            }
            .offset(x: offsetX)
        }
        .aspectRatio(100 / 220, contentMode: .fit)
    }

    private func fill(_ m: MuscleGroup) -> Color {
        let sets = counts[m] ?? 0
        if sets <= 0 { return Color.gray.opacity(0.28) }
        let intensity = min(1, 0.3 + sets / 16)
        return Color.accentColor.opacity(intensity)
    }

    // MARK: - Geometry

    struct Blob {
        enum Kind { case ellipse, capsule, rounded(CGFloat) }
        var kind: Kind
        var rect: CGRect
        var rotation: Double = 0

        func path(scale: CGFloat) -> Path {
            let r = CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
            var p: Path = switch kind {
            case .ellipse: Path(ellipseIn: r)
            case .capsule: Path(roundedRect: r, cornerRadius: min(r.width, r.height) / 2)
            case .rounded(let c): Path(roundedRect: r, cornerRadius: c * scale)
            }
            if rotation != 0 {
                let center = CGPoint(x: r.midX, y: r.midY)
                p = p.applying(CGAffineTransform(translationX: -center.x, y: -center.y)
                    .concatenating(CGAffineTransform(rotationAngle: rotation * .pi / 180))
                    .concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
            }
            return p
        }

        /// Mirror across the body's vertical centre line (x = 50).
        var mirrored: Blob { Blob(kind: kind, rect: CGRect(x: 100 - rect.maxX, y: rect.minY, width: rect.width, height: rect.height), rotation: -rotation) }
    }

    struct Region { let muscle: MuscleGroup; let shape: Blob }

    private func pair(_ m: MuscleGroup, _ b: Blob) -> [Region] { [Region(muscle: m, shape: b), Region(muscle: m, shape: b.mirrored)] }

    private var silhouette: [Blob] {
        var parts: [Blob] = [
            Blob(kind: .ellipse, rect: CGRect(x: 41, y: 2, width: 18, height: 22)),          // head
            Blob(kind: .rounded(3), rect: CGRect(x: 45, y: 21, width: 10, height: 8)),       // neck
            Blob(kind: .rounded(10), rect: CGRect(x: 30, y: 27, width: 40, height: 76)),     // torso
        ]
        let left: [Blob] = [
            Blob(kind: .capsule, rect: CGRect(x: 19, y: 32, width: 12, height: 40), rotation: 8),   // upper arm
            Blob(kind: .capsule, rect: CGRect(x: 14, y: 68, width: 10, height: 40), rotation: 8),   // forearm
            Blob(kind: .ellipse, rect: CGRect(x: 11, y: 104, width: 9, height: 12)),                // hand
            Blob(kind: .capsule, rect: CGRect(x: 32, y: 98, width: 17, height: 62), rotation: 2),   // thigh
            Blob(kind: .capsule, rect: CGRect(x: 34, y: 156, width: 13, height: 52), rotation: 1),  // shin
            Blob(kind: .ellipse, rect: CGRect(x: 32, y: 204, width: 15, height: 8)),                // foot
        ]
        parts += left + left.map(\.mirrored)
        return parts
    }

    private var regions: [Region] {
        switch side {
        case .front:
            return pair(.chest, Blob(kind: .ellipse, rect: CGRect(x: 32, y: 34, width: 18, height: 16)))
                + pair(.shoulders, Blob(kind: .ellipse, rect: CGRect(x: 23, y: 29, width: 13, height: 13)))
                + pair(.biceps, Blob(kind: .capsule, rect: CGRect(x: 20, y: 42, width: 9, height: 24), rotation: 8))
                + pair(.forearms, Blob(kind: .capsule, rect: CGRect(x: 15, y: 72, width: 8, height: 28), rotation: 8))
                + [Region(muscle: .core, shape: Blob(kind: .rounded(5), rect: CGRect(x: 40, y: 52, width: 20, height: 42)))]
                + pair(.core, Blob(kind: .rounded(4), rect: CGRect(x: 32, y: 56, width: 7, height: 32), rotation: -4))
                + pair(.quads, Blob(kind: .capsule, rect: CGRect(x: 33, y: 104, width: 15, height: 48), rotation: 2))
                + pair(.calves, Blob(kind: .capsule, rect: CGRect(x: 35, y: 162, width: 9, height: 34), rotation: 1))
        case .back:
            return [Region(muscle: .traps, shape: Blob(kind: .rounded(6), rect: CGRect(x: 38, y: 26, width: 24, height: 20)))]
                + pair(.shoulders, Blob(kind: .ellipse, rect: CGRect(x: 23, y: 29, width: 13, height: 13)))
                + pair(.back, Blob(kind: .rounded(6), rect: CGRect(x: 32, y: 44, width: 17, height: 34), rotation: -6))
                + [Region(muscle: .back, shape: Blob(kind: .rounded(4), rect: CGRect(x: 42, y: 78, width: 16, height: 16)))]
                + pair(.triceps, Blob(kind: .capsule, rect: CGRect(x: 20, y: 42, width: 9, height: 24), rotation: 8))
                + pair(.forearms, Blob(kind: .capsule, rect: CGRect(x: 15, y: 72, width: 8, height: 28), rotation: 8))
                + pair(.glutes, Blob(kind: .ellipse, rect: CGRect(x: 32, y: 92, width: 18, height: 20)))
                + pair(.hamstrings, Blob(kind: .capsule, rect: CGRect(x: 33, y: 114, width: 15, height: 40), rotation: 2))
                + pair(.calves, Blob(kind: .capsule, rect: CGRect(x: 34, y: 160, width: 12, height: 34), rotation: 1))
        }
    }
}

/// Muscle map screen: front/back, legend, tap for details.
struct MuscleMapScreen: View {
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @State private var selected: MuscleGroup?
    @State private var week = Date.now

    var body: some View {
        let stats = TrainingStats(firstWeekday: firstWeekday)
        let completed = sessions.filter(\.isCompleted)
        let weekSessions = stats.sessions(completed, in: stats.weekInterval(containing: week))
        let counts = stats.muscleSetCounts(weekSessions)
        let fourWeeks = stats.sessions(completed, in: DateInterval(start: stats.shiftWeek(week, by: -3),
                                                                   end: stats.weekInterval(containing: week).end))
        let monthCounts = stats.muscleSetCounts(fourWeeks)

        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Button { week = stats.shiftWeek(week, by: -1) } label: { Image(systemName: "chevron.left") }
                    Spacer()
                    Text(stats.calendar.isDate(week, equalTo: .now, toGranularity: .weekOfYear)
                         ? "This week" : "Week of \(stats.weekStart(week).formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.headline)
                    Spacer()
                    Button { week = stats.shiftWeek(week, by: 1) } label: { Image(systemName: "chevron.right") }
                        .disabled(stats.weekStart(week) >= stats.weekStart(.now))
                }
                .padding(.horizontal)

                Card {
                    HStack(alignment: .top, spacing: 16) {
                        VStack {
                            Text("Front").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            MuscleMapView(side: .front, counts: counts, selected: selected) { tap($0) }
                        }
                        VStack {
                            Text("Back").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            MuscleMapView(side: .back, counts: counts, selected: selected) { tap($0) }
                        }
                    }
                    .frame(height: 320)
                    legend
                }

                if let m = selected {
                    MuscleDetailCard(muscle: m, weekSets: counts[m] ?? 0, fourWeekSets: monthCounts[m] ?? 0,
                                     sessions: completed, unit: unit)
                }

                Card {
                    SectionTitle(title: "Working sets by muscle")
                    ForEach(MuscleGroup.allCases) { m in
                        Button { tap(m) } label: {
                            HStack {
                                Text(m.displayName)
                                Spacer()
                                if (counts[m] ?? 0) == 0 {
                                    Text("Not trained").font(.caption).foregroundStyle(Color.decrease)
                                } else {
                                    Text("\(Fmt.number(counts[m] ?? 0)) sets").monospacedDigit()
                                }
                                Text("· \(Fmt.number((monthCounts[m] ?? 0) / 4))/wk avg")
                                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                            .font(.subheadline)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("The map shows what you logged — it can't measure muscle recovery or growth.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding()
        }
    }

    private func tap(_ m: MuscleGroup) {
        Haptics.tap()
        withAnimation(.snappy) { selected = selected == m ? nil : m }
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendItem(Color.gray.opacity(0.28), "Not trained")
            legendItem(Color.accentColor.opacity(0.4), "1–5 sets")
            legendItem(Color.accentColor.opacity(0.7), "6–10")
            legendItem(Color.accentColor, "10+")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private func legendItem(_ c: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(c).frame(width: 10, height: 10)
            Text(text)
        }
    }
}

struct MuscleDetailCard: View {
    let muscle: MuscleGroup
    let weekSets: Double
    let fourWeekSets: Double
    let sessions: [WorkoutSession]
    let unit: WeightUnit

    var body: some View {
        let entries = sessions.flatMap { s in
            s.orderedExercises.filter { we in
                guard let ex = we.exercise, !we.completedWorkingSets.isEmpty else { return false }
                return ex.primaryMuscle == muscle || ex.secondaryMuscles.contains(muscle)
            }.map { (session: s, we: $0) }
        }
        Card {
            SectionTitle(title: muscle.displayName, trailing: "\(Fmt.number(weekSets)) sets this week")
            Text("Last 4 weeks: \(Fmt.number(fourWeekSets)) working sets").font(.caption).foregroundStyle(.secondary)
            if entries.isEmpty {
                Text("No logged exercises for this muscle yet.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(entries.prefix(8), id: \.we.id) { item in
                HStack {
                    VStack(alignment: .leading) {
                        Text(item.we.exercise?.name ?? item.we.exerciseName).font(.subheadline.weight(.medium))
                        Text(item.we.completedWorkingSets.map { Fmt.set(PerformedSet($0), kind: item.we.kind, unit: unit) }
                            .joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Text(item.session.startedAt.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
