import SwiftUI
import SwiftData

struct MyWeekView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Routine.sortOrder) private var routines: [Routine]
    @Query private var schedule: [ScheduleEntry]
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2
    @State private var askNewDay = false
    @State private var newDayName = ""
    @State private var path: [Routine] = []

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AnimatedBackground(theme: .week)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        ScreenHeader(eyebrow: "Your plan", title: "My Week",
                                     subtitle: "What you train each day. Tap a day to change it.")
                            .padding(.top, 12)

                        GlassCard(padding: 8) {
                            VStack(spacing: 0) {
                                let weekdays = TrainingStats(firstWeekday: firstWeekday).orderedWeekdays
                                ForEach(weekdays, id: \.self) { wd in
                                    scheduleRow(wd)
                                    if wd != weekdays.last { Divider().overlay(.white.opacity(0.2)).padding(.leading, 64) }
                                }
                            }
                        }

                        Text("YOUR DAYS").font(.footnote.weight(.heavy)).tracking(3).opacity(0.8).padding(.top, 6)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                            ForEach(routines) { r in
                                NavigationLink(value: r) { dayCard(r) }.buttonStyle(.plain)
                            }
                            Button { askNewDay = true } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: "plus").font(.title.weight(.bold))
                                    Text("New day").font(.headline)
                                }
                                .frame(maxWidth: .infinity, minHeight: 120)
                                .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6])).opacity(0.7))
                            }
                            .buttonStyle(.plain)
                        }

                        Text("EXERCISES").font(.footnote.weight(.heavy)).tracking(3).opacity(0.8).padding(.top, 6)
                        NavigationLink { ExercisesView() } label: {
                            GlassCard {
                                HStack(spacing: 14) {
                                    Image(systemName: "list.bullet.rectangle.portrait.fill").font(.title2.weight(.bold))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Your exercise list").font(.headline.weight(.heavy))
                                        Text("Add your own, rename or delete exercises").font(.caption.weight(.semibold)).opacity(0.8)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).opacity(0.7)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        Text("SETTINGS").font(.footnote.weight(.heavy)).tracking(3).opacity(0.8).padding(.top, 6)
                        SettingsCard()
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 190)
                }
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Routine.self) { DayPlanView(routine: $0) }
        }
        .alert("New day", isPresented: $askNewDay) {
            TextField("e.g. Push, Abs, Upper body", text: $newDayName)
            Button("Create") {
                let name = newDayName.trimmingCharacters(in: .whitespaces)
                newDayName = ""
                guard !name.isEmpty else { return }
                path.append(WorkoutStore.createRoutine(named: name, context: context))
            }
            Button("Cancel", role: .cancel) { newDayName = "" }
        }
    }

    private func scheduleRow(_ weekday: Int) -> some View {
        let routine = schedule.first { $0.weekday == weekday }?.routine
        let isToday = Calendar.current.component(.weekday, from: .now) == weekday
        let theme = DayTheme.for(routine?.name)
        return Menu {
            Picker("Day", selection: Binding(
                get: { routine?.id },
                set: { id in
                    WorkoutStore.setSchedule(weekday: weekday, to: routines.first { $0.id == id }, context: context)
                    Haptics.tap()
                })) {
                Label("Rest", systemImage: "moon.zzz.fill").tag(UUID?.none)
                ForEach(routines) { r in
                    Label(r.name, systemImage: DayTheme.for(r.name).symbol).tag(UUID?.some(r.id))
                }
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: theme.symbol).font(.headline.weight(.bold))
                    .frame(width: 42, height: 42)
                    .background(theme.gradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(Calendar.current.weekdaySymbols[weekday - 1] + (isToday ? "  ·  today" : ""))
                        .font(.caption.weight(.heavy)).opacity(0.75)
                    Text(routine?.name ?? "Rest").font(.headline.weight(.heavy))
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.bold)).opacity(0.6)
            }
            .padding(.horizontal, 8).padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .foregroundStyle(.white)
    }

    private func dayCard(_ r: Routine) -> some View {
        let theme = DayTheme.for(r.name)
        let names = r.orderedExercises.compactMap { $0.exercise?.name }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: theme.symbol).font(.title3.weight(.bold))
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).opacity(0.7)
            }
            Spacer(minLength: 4)
            Text(r.name).font(.title3.weight(.black)).lineLimit(1)
            if !r.muscleGroups.isEmpty {
                Text(r.muscleGroups.joinedNames).font(.caption.weight(.bold)).lineLimit(2)
            }
            Text(names.isEmpty ? "No exercises yet" : "\(names.count) exercises").font(.caption.weight(.semibold)).opacity(0.85)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
        .background(theme.gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: theme.symbol).font(.system(size: 64, weight: .bold)).opacity(0.12).offset(x: 6, y: 6)
                .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
    }
}

// MARK: - One day's plan

struct DayPlanView: View {
    @Bindable var routine: Routine
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showPicker = false
    @State private var confirmDelete = false

    var body: some View {
        let exercises = routine.orderedExercises.filter { $0.exercise != nil }
        ZStack {
            AnimatedBackground(theme: DayTheme.for(routine.name))
            List {
                Group {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("DAY NAME").font(.footnote.weight(.heavy)).tracking(3).opacity(0.8)
                        TextField("Name", text: $routine.name)
                            .font(.system(size: 40, weight: .black, design: .rounded))
                            .submitLabel(.done)
                            .onSubmit { WorkoutStore.save(context) }
                    }
                    .padding(.top, 8)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Muscles").font(.headline)
                        MuscleChips(selected: routine.muscleGroups) { muscles in
                            WorkoutStore.setMuscles(muscles, for: routine, context: context)
                        }
                    }
                    .padding(.top, 4)
                    HStack {
                        Text("Exercises").font(.headline)
                        Spacer()
                        Text("Sets").font(.caption.weight(.semibold)).opacity(0.7)
                    }
                    .padding(.top, 6)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                ForEach(exercises) { re in
                    @Bindable var re = re
                    HStack {
                        Text(re.exercise?.name ?? "").font(.body.weight(.bold))
                        Spacer()
                        Stepper("\(re.targetSets)", value: $re.targetSets, in: 1...10)
                            .fixedSize()
                            .font(.headline.monospacedDigit())
                            .onChange(of: re.targetSets) { _, _ in WorkoutStore.save(context) }
                    }
                    .listRowBackground(Rectangle().fill(.ultraThinMaterial))
                    .listRowSeparatorTint(.white.opacity(0.25))
                }
                .onDelete { offsets in
                    for i in offsets { WorkoutStore.removeExercise(exercises[i], context: context) }
                }
                .onMove { from, to in WorkoutStore.moveExercises(in: routine, from: from, to: to, context: context) }

                Group {
                    Button { showPicker = true } label: { Label("Add exercise", systemImage: "plus.circle.fill") }
                        .buttonStyle(PillButtonStyle())
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Delete this day", systemImage: "trash")
                    }
                    .buttonStyle(PillButtonStyle())
                    Text("Deleting a day keeps all the workouts you already logged.")
                        .font(.caption.weight(.semibold)).opacity(0.7)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))

                Color.clear.frame(height: 150).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
        }
        .foregroundStyle(.white)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .onDisappear {
            if routine.name.trimmingCharacters(in: .whitespaces).isEmpty { routine.name = "Workout" }
            WorkoutStore.save(context)
        }
        .sheet(isPresented: $showPicker) {
            ExercisePickerSheet(focus: routine.muscleGroups) { ex in
                WorkoutStore.addExercise(ex, to: routine, context: context)
            }
        }
        .confirmationDialog("Delete \(routine.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete day", role: .destructive) {
                dismiss()
                WorkoutStore.deleteRoutine(routine, context: context)
            }
        }
    }
}

// MARK: - Settings

struct SettingsCard: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.weightUnit) private var unitRaw = WeightUnit.lbs.rawValue
    @AppStorage(SettingsKey.defaultRest) private var defaultRest = 90
    @AppStorage(SettingsKey.autoStartRest) private var autoRest = true
    @AppStorage(SettingsKey.firstWeekday) private var firstWeekday = 2
    @AppStorage(SettingsKey.haptics) private var haptics = true

    var body: some View {
        GlassCard {
            VStack(spacing: 14) {
                row("Weight unit", icon: "scalemass.fill") {
                    Picker("", selection: Binding(get: { unitRaw }, set: { new in
                        let old = WeightUnit(rawValue: unitRaw) ?? .lbs
                        UnitConversion.convertAll(in: context, from: old, to: WeightUnit(rawValue: new) ?? .lbs)
                        unitRaw = new
                    })) {
                        Text("lbs").tag(WeightUnit.lbs.rawValue)
                        Text("kg").tag(WeightUnit.kg.rawValue)
                    }
                    .pickerStyle(.segmented).frame(width: 120)
                }
                Divider().overlay(.white.opacity(0.2))
                row("Rest timer after each set", icon: "timer") {
                    Toggle("", isOn: $autoRest).labelsHidden().tint(DayTheme.up)
                }
                if autoRest {
                    row("Rest length", icon: "hourglass") {
                        Stepper(Fmt.seconds(defaultRest), value: $defaultRest, in: 15...600, step: 15)
                            .fixedSize().font(.headline.monospacedDigit())
                    }
                }
                Divider().overlay(.white.opacity(0.2))
                row("Week starts on", icon: "calendar") {
                    Picker("", selection: $firstWeekday) {
                        Text("Mon").tag(2)
                        Text("Sun").tag(1)
                    }
                    .pickerStyle(.segmented).frame(width: 120)
                }
                Divider().overlay(.white.opacity(0.2))
                row("Vibration", icon: "iphone.radiowaves.left.and.right") {
                    Toggle("", isOn: $haptics).labelsHidden().tint(DayTheme.up)
                }
            }
        }
        .animation(.spring, value: autoRest)
    }

    private func row<C: View>(_ title: String, icon: String, @ViewBuilder trailing: () -> C) -> some View {
        HStack {
            Label(title, systemImage: icon).font(.subheadline.weight(.bold))
            Spacer()
            trailing()
        }
    }
}
