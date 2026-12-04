import SwiftUI
import SwiftData

@main
struct RepTrackApp: App {
    @State private var container = RepTrackApp.makeContainer()

    @MainActor
    private static func makeContainer() -> ModelContainer {
        #if DEBUG
        if DemoData.isEnabled { return Persistence.makeContainer(inMemory: true) }
        #endif
        return Persistence.makeContainer()
    }
    @State private var timer = RestTimer()

    var body: some Scene {
        WindowGroup {
            if AppEnvironment.isRunningTests {
                // Unit tests use this app as a host; keep it idle so it can't interfere.
                Color.clear
            } else {
                app
            }
        }
        .modelContainer(container)
    }

    private var app: some View {
            RootView()
                .environment(timer)
                .preferredColorScheme(.dark)
                .task {
                    #if DEBUG
                    if DemoData.isEnabled { DemoData.populate(container.mainContext); return }
                    #endif
                    ExerciseLibrary.seedIfNeeded(container.mainContext)
                    WorkoutStore.cleanUpLegacy(container.mainContext)
                }
    }
}

enum AppEnvironment {
    static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
}

enum AppTab: String, CaseIterable {
    case today, progress, week

    var title: String {
        switch self {
        case .today: "Today"
        case .progress: "Progress"
        case .week: "My Week"
        }
    }

    var icon: String {
        switch self {
        case .today: "dumbbell.fill"
        case .progress: "chart.line.uptrend.xyaxis"
        case .week: "calendar"
        }
    }
}

struct RootView: View {
    @State private var tab: AppTab = AppTab(rawValue: UserDefaults.standard.string(forKey: "tab") ?? "") ?? .today
    @Environment(RestTimer.self) private var timer
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.haptics) private var hapticsOn = true

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .today: TodayView()
                case .progress: ProgressTabView()
                case .week: MyWeekView()
                }
            }
            .transition(.opacity)

            VStack(spacing: 10) {
                if timer.isActive {
                    RestTimerPill()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                TabBar(selection: $tab)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 4)
        }
        .animation(.spring(duration: 0.4), value: tab)
        .animation(.spring(duration: 0.4), value: timer.isActive)
        .foregroundStyle(.white)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { timer.checkCompletion() }
        }
        .onChange(of: timer.finishedCount) { _, _ in Haptics.success() }
    }
}

struct TabBar: View {
    @Binding var selection: AppTab
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    selection = tab
                    Haptics.tap()
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon).font(.title3.weight(.bold))
                            .symbolEffect(.bounce, value: selection == tab)
                        Text(tab.title).font(.caption.weight(.bold))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background {
                        if selection == tab {
                            Capsule().fill(.white.opacity(0.2)).matchedGeometryEffect(id: "tab", in: ns)
                        }
                    }
                    .opacity(selection == tab ? 1 : 0.6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.25)))
        .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
    }
}

/// Floating rest countdown, shown above the tab bar while resting.
struct RestTimerPill: View {
    @Environment(RestTimer.self) private var timer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let remaining = timer.remaining(at: ctx.date)
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(.white.opacity(0.25), lineWidth: 4)
                    Circle().trim(from: 0, to: timer.totalDuration > 0 ? remaining / timer.totalDuration : 0)
                        .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.25), value: remaining)
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text("REST").font(.caption2.weight(.heavy)).tracking(2).opacity(0.75)
                    Text(Fmt.seconds(Int(remaining.rounded(.up))))
                        .font(.title3.weight(.black).monospacedDigit())
                        .contentTransition(.numericText(countsDown: true))
                }
                Spacer()
                Button("−15") { timer.extend(by: -15) }.buttonStyle(MiniButton())
                Button("+15") { timer.extend(by: 15) }.buttonStyle(MiniButton())
                Button { timer.skip() } label: { Image(systemName: "xmark") }.buttonStyle(MiniButton())
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.25)))
            .onChange(of: remaining <= 0) { _, done in if done { timer.checkCompletion() } }
        }
    }

    struct MiniButton: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.subheadline.weight(.heavy))
                .frame(minWidth: 40, minHeight: 34)
                .background(.white.opacity(configuration.isPressed ? 0.35 : 0.18), in: Capsule())
        }
    }
}
