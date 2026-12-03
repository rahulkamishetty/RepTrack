import SwiftUI
import SwiftData

struct ProfileView: View {
    @Environment(\.modelContext) private var context
    @Query private var sessions: [WorkoutSession]
    @AppStorage(SettingsKey.userName) private var userName = ""
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @AppStorage(SettingsKey.weeklyTarget) private var weeklyTarget = 4
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2
    @AppStorage(SettingsKey.autoStartRest) private var autoStartRest = true
    @AppStorage(SettingsKey.defaultRest) private var defaultRest = 90
    @AppStorage(SettingsKey.restNotifications) private var restNotifications = true
    @AppStorage(SettingsKey.haptics) private var haptics = true
    @AppStorage(SettingsKey.showRPE) private var showRPE = false
    @AppStorage(SettingsKey.iCloudSync) private var iCloudSync = false

    @State private var pendingUnit: WeightUnit?
    @State private var exportURL: URL?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Your name", text: $userName)
                    LabeledContent("Workouts logged", value: "\(sessions.filter(\.isCompleted).count)")
                }

                Section("Training") {
                    NavigationLink { ScheduleEditorView() } label: { Label("Weekly Schedule", systemImage: "calendar") }
                    NavigationLink { ExerciseLibraryView() } label: { Label("Exercise Library", systemImage: "books.vertical") }
                    NavigationLink { BodyTrackingView() } label: { Label("Body & Measurements", systemImage: "figure.arms.open") }
                    Stepper("Weekly target: \(weeklyTarget) workouts", value: $weeklyTarget, in: 1...14)
                    Picker("Week starts on", selection: $firstWeekday) {
                        Text("Monday").tag(2)
                        Text("Sunday").tag(1)
                        Text("Saturday").tag(7)
                    }
                }

                Section {
                    Picker("Units", selection: Binding(get: { unit }, set: { if $0 != unit { pendingUnit = $0 } })) {
                        ForEach(WeightUnit.allCases) { Text($0 == .lbs ? "Pounds (lbs, in)" : "Kilograms (kg, cm)").tag($0) }
                    }
                    NavigationLink { IncrementSettingsView() } label: { Label("Weight Increments", systemImage: "plusminus") }
                    Toggle("Show RPE / RIR input", isOn: $showRPE)
                } header: {
                    Text("Logging")
                }

                Section("Rest Timer") {
                    Toggle("Start automatically after a set", isOn: $autoStartRest)
                    Picker("Default rest", selection: $defaultRest) {
                        ForEach(RestTimer.presets, id: \.self) { Text(Fmt.seconds($0)).tag($0) }
                    }
                    Toggle("Notify when rest ends (background)", isOn: $restNotifications)
                        .onChange(of: restNotifications) { _, on in
                            if on { Task { _ = await Notifications.requestAuthorization() } }
                        }
                    Toggle("Haptic feedback", isOn: $haptics)
                }

                Section {
                    Toggle("iCloud Sync", isOn: $iCloudSync)
                } header: {
                    Text("Data")
                } footer: {
                    Text("Takes effect after restarting the app. Requires the iCloud (CloudKit) capability in the Xcode project — see README. Without it, data stays on this device only.")
                }

                Section {
                    Button { exportURL = DataExport.writeCSV(sessions, unit: unit) } label: {
                        Label("Export Workouts (CSV)", systemImage: "square.and.arrow.up")
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) { Label("Share Export File", systemImage: "doc") }
                    }
                }

                Section {
                    NavigationLink("How metrics are calculated") { MetricDefinitionsView() }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        DisclaimerText()
                        Text("RepTrack works fully offline. No account, no tracking.").font(.caption2)
                    }
                }
            }
            .navigationTitle("Profile")
            .confirmationDialog("Switch to \(pendingUnit?.symbol ?? "")?", isPresented: .init(
                get: { pendingUnit != nil }, set: { if !$0 { pendingUnit = nil } }), titleVisibility: .visible) {
                Button("Convert all my data") {
                    if let new = pendingUnit {
                        UnitConversion.convertAll(in: context, from: unit, to: new)
                        unit = new
                    }
                    pendingUnit = nil
                }
                Button("Cancel", role: .cancel) { pendingUnit = nil }
            } message: {
                Text("All logged weights, targets and measurements will be converted so your history stays accurate.")
            }
            .onAppear { if restNotifications { Task { _ = await Notifications.requestAuthorization() } } }
        }
    }
}

// MARK: - Increments

struct IncrementSettingsView: View {
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @State private var values: [Equipment: Double] = [:]

    var body: some View {
        Form {
            Section {
                ForEach(Equipment.allCases) { eq in
                    HStack {
                        Text(eq.displayName)
                        Spacer()
                        TextField("", value: Binding(
                            get: { values[eq] ?? eq.defaultIncrement(unit: unit) },
                            set: { values[eq] = $0; UserDefaults.standard.set($0, forKey: SettingsKey.increment(eq)) }),
                                  format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                        Text(unit.symbol).foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("Used by the +/− buttons and by progression suggestions. You can also set a custom increment per exercise in the Exercise Library.")
            }
            Section {
                Button("Reset to defaults") {
                    for eq in Equipment.allCases { UserDefaults.standard.removeObject(forKey: SettingsKey.increment(eq)) }
                    load()
                }
            }
        }
        .navigationTitle("Weight Increments")
        .onAppear(perform: load)
    }

    private func load() {
        values = Dictionary(uniqueKeysWithValues: Equipment.allCases.map { eq in
            let v = UserDefaults.standard.double(forKey: SettingsKey.increment(eq))
            return (eq, v > 0 ? v : eq.defaultIncrement(unit: unit))
        })
    }
}

// MARK: - Schedule

struct ScheduleEditorView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ScheduleEntry.weekday) private var entries: [ScheduleEntry]
    @Query(sort: \Routine.sortOrder) private var routines: [Routine]
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2

    private var orderedWeekdays: [Int] { (0..<7).map { (firstWeekday - 1 + $0) % 7 + 1 } }

    var body: some View {
        Form {
            Section {
                ForEach(orderedWeekdays, id: \.self) { wd in
                    Picker(Calendar.current.weekdaySymbols[wd - 1], selection: Binding<UUID?>(
                        get: { entry(wd)?.routine?.id },
                        set: { id in
                            let e = entry(wd) ?? { let n = ScheduleEntry(weekday: wd); context.insert(n); return n }()
                            e.routine = routines.first { $0.id == id }
                            try? context.save()
                        })) {
                        Text("Rest").tag(UUID?.none)
                        ForEach(routines) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
            } footer: {
                Text("Your Home screen shows today's workout and upcoming days from this schedule. Create or edit routines in the Workout tab.")
            }
        }
        .navigationTitle("Weekly Schedule")
    }

    private func entry(_ wd: Int) -> ScheduleEntry? { entries.first { $0.weekday == wd } }
}
