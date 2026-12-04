import SwiftUI

// MARK: - Day themes

/// Colours, icon and watermark word for a workout day, picked from its name.
struct DayTheme: Equatable {
    let colors: [Color]
    let symbol: String
    let word: String

    static let up = Color(red: 0.20, green: 0.85, blue: 0.55)
    static let same = Color(red: 1.0, green: 0.80, blue: 0.25)
    static let down = Color(red: 1.0, green: 0.55, blue: 0.25)

    static let progress = DayTheme(colors: [Color(red: 0.25, green: 0.20, blue: 0.95), Color(red: 0.10, green: 0.65, blue: 0.95),
                                            Color(red: 0.45, green: 0.15, blue: 0.80)],
                                   symbol: "chart.line.uptrend.xyaxis", word: "PROGRESS")
    static let week = DayTheme(colors: [Color(red: 0.10, green: 0.55, blue: 0.75), Color(red: 0.35, green: 0.25, blue: 0.90),
                                        Color(red: 0.05, green: 0.75, blue: 0.65)],
                               symbol: "calendar", word: "WEEK")
    static let rest = DayTheme(colors: [Color(red: 0.25, green: 0.30, blue: 0.55), Color(red: 0.45, green: 0.35, blue: 0.75),
                                        Color(red: 0.15, green: 0.45, blue: 0.65)],
                               symbol: "moon.zzz.fill", word: "REST")

    private static let palettes: [(keys: [String], colors: [Color], symbol: String)] = [
        (["chest", "push", "pec"], [Color(red: 1.0, green: 0.42, blue: 0.29), Color(red: 0.96, green: 0.20, blue: 0.48), Color(red: 0.55, green: 0.22, blue: 0.95)], "flame.fill"),
        (["back", "pull", "lat"], [Color(red: 0.0, green: 0.75, blue: 0.95), Color(red: 0.15, green: 0.35, blue: 0.95), Color(red: 0.30, green: 0.20, blue: 0.75)], "figure.rower"),
        (["leg", "squat", "lower", "glute"], [Color(red: 0.15, green: 0.80, blue: 0.45), Color(red: 0.0, green: 0.65, blue: 0.65), Color(red: 0.10, green: 0.35, blue: 0.55)], "figure.run"),
        (["arm", "bicep", "tricep", "curl"], [Color(red: 1.0, green: 0.75, blue: 0.15), Color(red: 1.0, green: 0.45, blue: 0.20), Color(red: 0.85, green: 0.20, blue: 0.35)], "dumbbell.fill"),
        (["shoulder", "delt"], [Color(red: 0.95, green: 0.35, blue: 0.75), Color(red: 0.60, green: 0.25, blue: 0.95), Color(red: 0.30, green: 0.20, blue: 0.70)], "figure.boxing"),
        (["core", "abs", "ab "], [Color(red: 0.0, green: 0.80, blue: 0.75), Color(red: 0.20, green: 0.50, blue: 0.95), Color(red: 0.10, green: 0.30, blue: 0.60)], "figure.core.training"),
        (["upper", "full", "body"], [Color(red: 0.95, green: 0.30, blue: 0.30), Color(red: 0.55, green: 0.25, blue: 0.90), Color(red: 0.15, green: 0.40, blue: 0.85)], "figure.strengthtraining.traditional"),
        (["cardio", "run", "hiit"], [Color(red: 1.0, green: 0.30, blue: 0.40), Color(red: 1.0, green: 0.60, blue: 0.20), Color(red: 0.75, green: 0.15, blue: 0.45)], "heart.fill"),
    ]

    static func `for`(_ name: String?) -> DayTheme {
        guard let name, !name.isEmpty else { return rest }
        let lower = name.lowercased() + " "
        let word = String(name.split(separator: " ").first ?? Substring(name)).uppercased()
        if let match = palettes.first(where: { p in p.keys.contains { lower.contains($0) } }) {
            return DayTheme(colors: match.colors, symbol: match.symbol, word: word)
        }
        // Unknown names still get a stable, distinct palette.
        let index = abs(name.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }) % palettes.count
        return DayTheme(colors: palettes[index].colors, symbol: "bolt.fill", word: word)
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [colors[0], colors[1]], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Animated background with watermark

/// Slowly drifting mesh gradient with a giant faded word and icon behind the content.
struct AnimatedBackground: View {
    let theme: DayTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { ctx in
            let t = reduceMotion ? 0 : ctx.date.timeIntervalSinceReferenceDate
            Color.clear
                .background { mesh(t) }
                .overlay { GeometryReader { geo in watermark(t).frame(width: geo.size.width, height: geo.size.height) } }
                .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.8), value: theme)
    }

    @ViewBuilder
    private func mesh(_ t: Double) -> some View {
        let c = theme.colors
        if #available(iOS 18.0, *) {
            meshGradient(t)
        } else {
            LinearGradient(colors: [c[0], c[1], c[2], .black],
                           startPoint: UnitPoint(x: 0.2 + sin(t * 0.3) * 0.2, y: 0),
                           endPoint: UnitPoint(x: 0.8, y: 1))
        }
    }

    @available(iOS 18.0, *)
    private func meshGradient(_ t: Double) -> some View {
        let c = theme.colors
        let dx = Float(sin(t * 0.35) * 0.12), dy = Float(cos(t * 0.27) * 0.10)
        return MeshGradient(width: 3, height: 3, points: [
            [0, 0], [0.5 + dx, 0], [1, 0],
            [0, 0.45 + dy], [0.55 + dx, 0.45 - dy], [1, 0.5 + dx],
            [0, 1], [0.5 - dx, 1], [1, 1],
        ], colors: [
            c[0], c[1], c[2],
            c[1], c[2], c[0],
            .black, c[2].opacity(0.85), .black,
        ])
    }

    private func watermark(_ t: Double) -> some View {
        ZStack {
            Text(theme.word)
                .font(.system(size: 180, weight: .black, design: .rounded))
                .foregroundStyle(.white.opacity(0.07))
                .fixedSize()
                .rotationEffect(.degrees(-90))
                .offset(x: 140, y: 40 + sin(t * 0.2) * 30)
            Image(systemName: theme.symbol)
                .font(.system(size: 300, weight: .bold))
                .foregroundStyle(.white.opacity(0.05))
                .rotationEffect(.degrees(-18 + sin(t * 0.15) * 6))
                .offset(x: -120 + cos(t * 0.18) * 14, y: 260)
        }
    }
}

// MARK: - Building blocks

struct GlassCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 1))
    }
}

struct ScreenHeader: View {
    let eyebrow: String
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(eyebrow.uppercased()).font(.footnote.weight(.heavy)).tracking(3).opacity(0.8)
            Text(title)
                .font(.system(size: 42, weight: .black, design: .rounded))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            if let subtitle {
                Text(subtitle).font(.subheadline.weight(.semibold)).opacity(0.9)
            }
        }
    }
}

/// "+10 lbs" (green) / "Same" (yellow) / "−5 lbs" (orange).
struct ChangeChip: View {
    let delta: Double
    var suffix: String

    var body: some View {
        let (text, icon, color): (String, String, Color) =
            delta > 0.001 ? ("+\(Fmt.number(delta)) \(suffix)", "arrow.up.right", DayTheme.up)
            : delta < -0.001 ? ("−\(Fmt.number(-delta)) \(suffix)", "arrow.down.right", DayTheme.down)
            : ("Same", "equal", DayTheme.same)
        Label(text, systemImage: icon)
            .font(.caption.weight(.heavy))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(color.opacity(0.25), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.7)))
            .foregroundStyle(color)
            .transition(.scale.combined(with: .opacity))
    }
}

struct PillButtonStyle: ButtonStyle {
    var filled = false
    var tint: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.heavy))
            .padding(.horizontal, 18).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(filled ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.18)), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(filled ? 0 : 0.35)))
            .foregroundStyle(filled ? tint : .white)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

struct DayTile: View {
    let name: String
    var selected = false
    var size: CGFloat = 62

    var body: some View {
        let theme = DayTheme.for(name)
        VStack(spacing: 6) {
            Image(systemName: theme.symbol)
                .font(.system(size: size * 0.36, weight: .bold))
                .frame(width: size, height: size)
                .background(theme.gradient, in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).strokeBorder(.white, lineWidth: selected ? 3 : 0))
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                .scaleEffect(selected ? 1.06 : 1)
            Text(name).font(.caption.weight(.bold)).lineLimit(1).frame(maxWidth: size + 20)
        }
        .animation(.spring(duration: 0.35, bounce: 0.4), value: selected)
    }
}

// MARK: - Confetti

/// A short confetti burst. Change `trigger` to fire it.
struct ConfettiBurst: View {
    let trigger: Int
    @State private var start: Date?

    private struct Piece {
        let angle: Double, speed: Double, spin: Double, size: CGFloat, color: Color, delay: Double
    }

    private static let colors: [Color] = [.yellow, .pink, .orange, .mint, .cyan, .white, .purple]
    private let pieces: [Piece] = (0..<70).map { i in
        var g = SeededGenerator(seed: UInt64(i + 1))
        return Piece(angle: Double.random(in: -.pi * 0.95 ... -.pi * 0.05, using: &g),
                     speed: Double.random(in: 380...820, using: &g),
                     spin: Double.random(in: -8...8, using: &g),
                     size: CGFloat.random(in: 6...12, using: &g),
                     color: colors[i % colors.count],
                     delay: Double.random(in: 0...0.12, using: &g))
    }

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { ctx in
            Canvas { gc, size in
                guard let start else { return }
                let t = ctx.date.timeIntervalSince(start)
                guard t < 2.6 else { return }
                let origin = CGPoint(x: size.width / 2, y: size.height * 0.55)
                for p in pieces {
                    let tt = max(0, t - p.delay)
                    let x = origin.x + cos(p.angle) * p.speed * tt
                    let y = origin.y + sin(p.angle) * p.speed * tt + 900 * tt * tt / 2
                    let alpha = max(0, 1 - tt / 2.4)
                    var c = gc
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(p.spin * tt))
                    c.fill(Path(roundedRect: CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.size / 2), cornerRadius: 1.5),
                           with: .color(p.color.opacity(alpha)))
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
        .onChange(of: trigger) { _, _ in
            start = .now
            Task { try? await Task.sleep(for: .seconds(2.7)); start = nil }
        }
    }
}

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
