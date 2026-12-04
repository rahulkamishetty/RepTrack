import SwiftUI
import SwiftData
import Charts

struct ProgressTabView: View {
    @Query(sort: \WorkoutSession.startedAt) private var sessions: [WorkoutSession]
    @AppStorage(SettingsKey.weightUnit) private var unitRaw = WeightUnit.lbs.rawValue
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2
    @State private var filter: String?
    @State private var appeared = false

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .lbs }

    var body: some View {
        let stats = TrainingStats(firstWeekday: firstWeekday)
        let all = WeeklyProgress.trends(from: sessions, stats: stats, weeks: 8)
        let days = Array(NSOrderedSet(array: all.map(\.dayName).filter { !$0.isEmpty })) as? [String] ?? []
        let trends = filter.map { f in all.filter { $0.dayName == f } } ?? all
        let compared = trends.filter { $0.status != .new }

        ZStack {
            AnimatedBackground(theme: filter.map { DayTheme.for($0) }.map { DayTheme(colors: $0.colors, symbol: "chart.line.uptrend.xyaxis", word: "PROGRESS") } ?? .progress)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(eyebrow: "Week by week", title: "Getting stronger?")
                        .padding(.top, 12)

                    if all.isEmpty {
                        GlassCard(padding: 22) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("📈  Nothing here yet").font(.title2.weight(.black))
                                Text("Log your sets on the Today tab. After two weeks you'll see whether each exercise is going up.")
                                    .font(.subheadline.weight(.semibold)).opacity(0.85)
                            }
                        }
                    } else {
                        if days.count > 1 { filterChips(days) }
                        HStack(spacing: 10) {
                            counter(compared.filter { $0.status == .heavier }.count, "heavier", DayTheme.up)
                            counter(compared.filter { $0.status == .same }.count, "same", DayTheme.same)
                            counter(compared.filter { $0.status == .lighter }.count, "lighter", DayTheme.down)
                        }
                        Text("Latest week vs the week before, for each exercise.")
                            .font(.caption.weight(.semibold)).opacity(0.75)

                        ForEach(Array(trends.enumerated()), id: \.element.id) { i, t in
                            TrendCard(trend: t, unit: unit, stats: stats)
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 30)
                                .animation(.spring(duration: 0.5).delay(Double(min(i, 8)) * 0.06), value: appeared)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 190)
                .animation(.spring(duration: 0.4), value: filter)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear { appeared = true }
        .onDisappear { appeared = false }
    }

    private func filterChips(_ days: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", selected: filter == nil) { filter = nil }
                ForEach(days, id: \.self) { d in
                    chip(d, selected: filter == d) { filter = d }
                }
            }
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.tap()
        } label: {
            Text(title).font(.subheadline.weight(.heavy))
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.18)), in: Capsule())
                .foregroundStyle(selected ? Color.black.opacity(0.8) : .white)
        }
        .buttonStyle(.plain)
    }

    private func counter(_ n: Int, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(n)").font(.system(size: 34, weight: .black, design: .rounded)).foregroundStyle(color)
                .contentTransition(.numericText(value: Double(n)))
            Text(label).font(.caption.weight(.bold)).opacity(0.85)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct TrendCard: View {
    let trend: ExerciseTrend
    let unit: WeightUnit
    let stats: TrainingStats

    private var suffix: String { trend.usesWeight ? unit.symbol : "reps" }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trend.name).font(.headline.weight(.heavy))
                        Text(subtitle).font(.caption.weight(.semibold)).opacity(0.8)
                    }
                    Spacer()
                    if let change = trend.change { ChangeChip(delta: change, suffix: suffix) }
                }

                if trend.weeks.count > 1 {
                    chart
                    if let total = trend.totalChange {
                        let n = trend.weeks.count
                        Text(total > 0 ? "▲ \(Fmt.number(total)) \(suffix) in \(n) weeks"
                             : total < 0 ? "▼ \(Fmt.number(-total)) \(suffix) in \(n) weeks" : "Holding steady over \(n) weeks")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(total > 0 ? DayTheme.up : total < 0 ? DayTheme.down : DayTheme.same)
                    }
                } else {
                    Text("First week logged — next week you'll see if it went up.")
                        .font(.caption.weight(.semibold)).opacity(0.75)
                }
            }
        }
    }

    private var subtitle: String {
        guard let latest = trend.latest else { return trend.dayName }
        let best = trend.usesWeight ? Fmt.weight(latest.best, unit) : "\(Int(latest.best)) reps"
        let when = latest.start == stats.weekStart(.now) ? "this week" : "week of " + latest.start.formatted(.dateTime.month(.abbreviated).day())
        return [trend.dayName, "\(best) \(when)"].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var chart: some View {
        let values = trend.weeks.map(\.best)
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let pad = max(2, (hi - lo) * 0.25)
        let color = trend.status == .lighter ? DayTheme.down : DayTheme.up
        return Chart {
            ForEach(trend.weeks) { w in
                let label = w.start.formatted(.dateTime.month(.abbreviated).day())
                AreaMark(x: .value("Week", label), yStart: .value(suffix, lo - pad), yEnd: .value(suffix, w.best))
                    .foregroundStyle(LinearGradient(colors: [color.opacity(0.45), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Week", label), y: .value(suffix, w.best))
                    .foregroundStyle(.white)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Week", label), y: .value(suffix, w.best))
                    .foregroundStyle(.white)
                    .symbolSize(w.id == trend.latest?.id ? 90 : 30)
                    .annotation(position: .top, spacing: 4) {
                        if w.id == trend.latest?.id {
                            Text(Fmt.number(w.best)).font(.caption2.weight(.black)).foregroundStyle(.white)
                        }
                    }
            }
        }
        .chartYScale(domain: (lo - pad)...(hi + pad))
        .chartXScale(range: .plotDimension(padding: 16))
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel().font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(height: 130)
    }
}
