import SwiftUI

// MARK: - Card container

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

extension Color {
    #if os(iOS)
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
    static let screenBackground = Color(uiColor: .systemGroupedBackground)
    static let fieldBackground = Color(uiColor: .tertiarySystemFill)
    #else
    static let cardBackground = Color.gray.opacity(0.12)
    static let screenBackground = Color.clear
    static let fieldBackground = Color.gray.opacity(0.15)
    #endif

    static let improve = Color.green
    static let decrease = Color.orange
    static let warmup = Color.yellow
    static let drop = Color.purple
    static let record = Color(red: 1.0, green: 0.72, blue: 0.0)
}

struct SectionTitle: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.bold))
            Spacer()
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(.secondary) }
        }
    }
}

// MARK: - Stat tile

struct StatTile: View {
    let title: String
    let value: String
    var detail: String? = nil
    var symbol: String? = nil
    var tint: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).foregroundStyle(tint) }
                Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            if let detail {
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Change badge
// Green for improvement, neutral for unchanged, subtle orange for decreases (which may be an
// intentional deload, so never red).

struct ChangeBadge: View {
    let percent: Double?
    var missingText: String = "—"

    var body: some View {
        Group {
            if let percent {
                Text(abs(percent) < 0.05 ? "0%" : Fmt.percent(percent))
                    .foregroundStyle(color(percent))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(color(percent).opacity(0.14), in: Capsule())
            } else {
                Text(missingText).foregroundStyle(.secondary)
            }
        }
        .font(.caption.weight(.semibold).monospacedDigit())
    }

    private func color(_ p: Double) -> Color {
        p > 0.05 ? .improve : p < -0.05 ? .decrease : .secondary
    }
}

struct MuscleChips: View {
    let muscles: [MuscleGroup]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(muscles) { m in
                    Text(m.displayName)
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }
}

struct SetTypeBadge: View {
    let type: SetType
    let number: Int

    var body: some View {
        Text(label)
            .font(.subheadline.weight(.bold).monospacedDigit())
            .foregroundStyle(color)
            .frame(width: 30, height: 30)
            .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var label: String {
        switch type {
        case .warmup: "W"
        case .working: "\(number)"
        case .drop: "D"
        }
    }

    private var color: Color {
        switch type {
        case .warmup: .warmup
        case .working: .primary
        case .drop: .drop
        }
    }
}

// MARK: - Date range filter

enum DateRangeFilter: String, CaseIterable, Identifiable {
    case week = "7D", month = "30D", quarter = "90D", half = "6M", year = "1Y", all = "All", custom = "Custom"

    var id: String { rawValue }

    func interval(custom: DateInterval? = nil, now: Date = .now) -> DateInterval {
        let cal = Calendar.current
        let start: Date? = switch self {
        case .week: cal.date(byAdding: .day, value: -7, to: now)
        case .month: cal.date(byAdding: .day, value: -30, to: now)
        case .quarter: cal.date(byAdding: .day, value: -90, to: now)
        case .half: cal.date(byAdding: .month, value: -6, to: now)
        case .year: cal.date(byAdding: .year, value: -1, to: now)
        case .all: .distantPast
        case .custom: custom?.start
        }
        if self == .custom, let custom { return custom }
        return DateInterval(start: start ?? .distantPast, end: now.addingTimeInterval(1))
    }
}

struct DateRangePicker: View {
    @Binding var filter: DateRangeFilter
    @Binding var customStart: Date
    @Binding var customEnd: Date

    var body: some View {
        VStack(spacing: 8) {
            Picker("Range", selection: $filter) {
                ForEach(DateRangeFilter.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if filter == .custom {
                HStack {
                    DatePicker("From", selection: $customStart, in: ...customEnd, displayedComponents: .date)
                    DatePicker("To", selection: $customEnd, in: customStart..., displayedComponents: .date)
                }
                .labelsHidden()
                .font(.caption)
            }
        }
    }

    var interval: DateInterval {
        let end = Calendar.current.startOfDay(for: customEnd).addingTimeInterval(86_399)
        return filter.interval(custom: DateInterval(start: Calendar.current.startOfDay(for: customStart), end: max(end, customStart)))
    }
}

// MARK: - PR banner

struct PRBanner: View {
    let celebration: PRCelebration
    var onDismiss: () -> Void

    @State private var appeared = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "trophy.fill")
                .font(.title2)
                .foregroundStyle(Color.record)
                .symbolEffect(.bounce, value: appeared)
            VStack(alignment: .leading, spacing: 2) {
                Text("New Personal Record!").font(.subheadline.weight(.heavy))
                Text("\(celebration.exerciseName) · \(celebration.kinds.map(\.displayName).joined(separator: ", "))")
                    .font(.caption.weight(.medium))
                Text("Previous best: \(celebration.previous)  →  New: \(celebration.new)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.caption.weight(.bold)).padding(6)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.record.opacity(0.6), lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .padding(.horizontal)
        .onAppear { appeared = true }
        .task(id: celebration.id) {
            try? await Task.sleep(for: .seconds(4))
            onDismiss()
        }
    }
}

// MARK: - Number stepper field used in the set rows

struct StepperField: View {
    let value: String
    var onMinus: () -> Void
    var onPlus: () -> Void
    var onTap: (() -> Void)? = nil
    var dimmed = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onMinus) {
                Image(systemName: "minus").font(.caption.weight(.bold)).frame(width: 26, height: 34)
            }
            Button { onTap?() } label: {
                Text(value)
                    .font(.body.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .foregroundStyle(dimmed ? .secondary : .primary)
            }
            Button(action: onPlus) {
                Image(systemName: "plus").font(.caption.weight(.bold)).frame(width: 26, height: 34)
            }
        }
        .buttonStyle(.borderless)
        .background(Color.fieldBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct DisclaimerText: View {
    var body: some View {
        Text("Recommendations are optional training guidance based on your logs — not medical advice or a guarantee of what you can lift safely.")
            .font(.caption2)
            .foregroundStyle(.secondary)
    }
}
