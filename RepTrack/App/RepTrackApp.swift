import SwiftUI
import SwiftData

@main
struct RepTrackApp: App {
    @State private var container = Persistence.makeContainer()
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(appState.timer)
                .tint(.accentColor)
                .task {
                    ExerciseLibrary.seedIfNeeded(container.mainContext)
                    appState.restoreActiveWorkout(container.mainContext)
                }
        }
        .modelContainer(container)
    }
}

/// App-wide navigation state: selected tab and the in-progress workout.
@MainActor
@Observable
final class AppState {
    enum Tab: Hashable { case home, workout, progress, history, profile }

    var selectedTab: Tab = .home
    var isWorkoutPresented = false
    let timer = RestTimer()
    private(set) var workout: ActiveWorkoutViewModel?

    var activeSession: WorkoutSession? { workout?.session }

    func start(routine: Routine?, context: ModelContext) {
        guard workout == nil else { isWorkoutPresented = true; return }
        let session = ActiveWorkoutViewModel.startWorkout(from: routine, name: routine == nil ? "Quick Workout" : nil, context: context)
        open(session, context: context)
    }

    func repeatWorkout(_ source: WorkoutSession, context: ModelContext) {
        guard workout == nil else { isWorkoutPresented = true; return }
        open(ActiveWorkoutViewModel.repeatWorkout(source, context: context), context: context)
    }

    private func open(_ session: WorkoutSession, context: ModelContext) {
        workout = ActiveWorkoutViewModel(session: session, context: context, timer: timer)
        isWorkoutPresented = true
        Haptics.success()
    }

    func endWorkout() {
        isWorkoutPresented = false
        workout = nil
    }

    /// After a crash, restart or force-quit, pick up the unfinished workout where it was left.
    func restoreActiveWorkout(_ context: ModelContext) {
        let active = SessionStatus.active.rawValue
        let descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.statusRaw == active },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        if workout == nil, let session = try? context.fetch(descriptor).first {
            workout = ActiveWorkoutViewModel(session: session, context: context, timer: timer)
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        TabView(selection: $appState.selectedTab) {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(AppState.Tab.home)
            WorkoutTabView()
                .tabItem { Label("Workout", systemImage: "dumbbell.fill") }
                .tag(AppState.Tab.workout)
            ProgressTabView()
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppState.Tab.progress)
            HistoryView()
                .tabItem { Label("History", systemImage: "calendar") }
                .tag(AppState.Tab.history)
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(AppState.Tab.profile)
        }
        .overlay(alignment: .bottom) {
            if appState.activeSession != nil && !appState.isWorkoutPresented {
                ResumeWorkoutBar()
                    .padding(.bottom, 58) // sit just above the tab bar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: appState.activeSession != nil)
        .fullScreenCover(isPresented: $appState.isWorkoutPresented) {
            if let workout = appState.workout {
                ActiveWorkoutView(viewModel: workout)
            }
        }
    }
}

/// Floating bar shown when a workout is in progress but its screen is closed.
struct ResumeWorkoutBar: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        if let session = appState.activeSession {
            Button {
                appState.isWorkoutPresented = true
            } label: {
                HStack {
                    Image(systemName: session.isPaused ? "pause.circle.fill" : "figure.strengthtraining.traditional")
                        .font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.name).font(.subheadline.weight(.semibold))
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            Text(session.isPaused ? "Paused · \(Fmt.duration(session.duration(at: ctx.date)))"
                                 : "In progress · \(Fmt.duration(session.duration(at: ctx.date)))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text("Resume").font(.subheadline.weight(.bold))
                    Image(systemName: "chevron.up")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.accentColor.opacity(0.4)))
                .padding(.horizontal, 12)
            }
            .buttonStyle(.plain)
        }
    }
}
