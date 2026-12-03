import SwiftUI
import SwiftData
import Charts
import PhotosUI
import LocalAuthentication

struct BodyTrackingView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var measurements: [BodyMeasurement]
    @AppStorage(SettingsKey.weightUnit) private var unit: WeightUnit = .lbs
    @AppStorage("targetBodyWeight") private var targetBodyWeight: Double = 0

    @State private var editing: BodyMeasurement?
    @State private var metric: Metric = .bodyWeight

    enum Metric: String, CaseIterable, Identifiable {
        case bodyWeight = "Weight", bodyFat = "Body fat", chest = "Chest", arm = "Arm", waist = "Waist", leg = "Leg"
        var id: String { rawValue }

        func value(_ m: BodyMeasurement) -> Double? {
            switch self {
            case .bodyWeight: m.bodyWeight
            case .bodyFat: m.bodyFatPercent
            case .chest: m.chest
            case .arm: m.arm
            case .waist: m.waist
            case .leg: m.leg
            }
        }

        func suffix(_ u: WeightUnit) -> String {
            switch self {
            case .bodyWeight: u.symbol
            case .bodyFat: "%"
            default: u.lengthSymbol
            }
        }
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Text("Target body weight")
                    Spacer()
                    TextField("Optional", value: Binding(get: { targetBodyWeight > 0 ? targetBodyWeight : nil },
                                                         set: { targetBodyWeight = $0 ?? 0 }), format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                    Text(unit.symbol).foregroundStyle(.secondary)
                }
                if let latest = measurements.first(where: { $0.bodyWeight != nil })?.bodyWeight, targetBodyWeight > 0 {
                    let diff = latest - targetBodyWeight
                    Text(abs(diff) < 0.1 ? "At target 🎯" : "\(Fmt.weight(abs(diff), unit)) \(diff > 0 ? "above" : "below") target")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } footer: {
                Text("Everything here is optional.")
            }

            Section("Trend") {
                Picker("Metric", selection: $metric) {
                    ForEach(Metric.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                let points = measurements.compactMap { m in metric.value(m).map { (m.date, $0) } }
                if points.count < 2 {
                    Text("Add at least two entries to see a trend.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Chart {
                        ForEach(points, id: \.0) { d, v in
                            LineMark(x: .value("Date", d), y: .value(metric.rawValue, v)).interpolationMethod(.catmullRom)
                            PointMark(x: .value("Date", d), y: .value(metric.rawValue, v))
                        }
                        if metric == .bodyWeight && targetBodyWeight > 0 {
                            RuleMark(y: .value("Target", targetBodyWeight)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                        }
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 180)
                }
            }

            Section {
                NavigationLink { ProgressPhotosView() } label: { Label("Progress Photos", systemImage: "photo.on.rectangle") }
            } footer: {
                Text("Photos are stored only inside RepTrack with iOS data protection — never in your photo library.")
            }

            Section("Entries") {
                if measurements.isEmpty {
                    Text("No entries yet.").foregroundStyle(.secondary)
                }
                ForEach(measurements) { m in
                    Button { editing = m } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.date.formatted(date: .abbreviated, time: .omitted)).font(.subheadline.weight(.semibold))
                            Text(summary(m)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { offsets in
                    for i in offsets { context.delete(measurements[i]) }
                    try? context.save()
                }
            }
        }
        .navigationTitle("Body")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    let m = BodyMeasurement()
                    context.insert(m)
                    editing = m
                } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $editing, onDismiss: cleanupEmpty) { m in
            NavigationStack { MeasurementEditor(measurement: m, unit: unit) }
        }
    }

    private func summary(_ m: BodyMeasurement) -> String {
        var parts: [String] = []
        if let w = m.bodyWeight { parts.append(Fmt.weight(w, unit)) }
        if let f = m.bodyFatPercent { parts.append("\(Fmt.number(f))% BF") }
        for (label, v) in [("Chest", m.chest), ("Arm", m.arm), ("Waist", m.waist), ("Leg", m.leg)] {
            if let v { parts.append("\(label) \(Fmt.number(v)) \(unit.lengthSymbol)") }
        }
        return parts.isEmpty ? "Empty entry" : parts.joined(separator: " · ")
    }

    /// Removes an entry that was added but left completely blank.
    private func cleanupEmpty() {
        for m in measurements where m.bodyWeight == nil && m.bodyFatPercent == nil && m.chest == nil
            && m.arm == nil && m.waist == nil && m.leg == nil && m.notes.isEmpty {
            context.delete(m)
        }
        try? context.save()
    }
}

struct MeasurementEditor: View {
    @Bindable var measurement: BodyMeasurement
    let unit: WeightUnit
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        Form {
            DatePicker("Date", selection: $measurement.date, displayedComponents: .date)
            Section("Body") {
                field("Body weight", $measurement.bodyWeight, unit.symbol)
                field("Body fat", $measurement.bodyFatPercent, "%")
            }
            Section("Measurements") {
                field("Chest", $measurement.chest, unit.lengthSymbol)
                field("Arm", $measurement.arm, unit.lengthSymbol)
                field("Waist", $measurement.waist, unit.lengthSymbol)
                field("Leg", $measurement.leg, unit.lengthSymbol)
            }
            Section("Notes") { TextField("Optional", text: $measurement.notes, axis: .vertical) }
        }
        .navigationTitle("Measurement")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { try? context.save(); dismiss() }
            }
        }
    }

    private func field(_ title: String, _ value: Binding<Double?>, _ suffix: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("—", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
            Text(suffix).foregroundStyle(.secondary).frame(width: 28, alignment: .leading)
        }
    }
}

// MARK: - Progress photos

struct ProgressPhotosView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ProgressPhoto.date, order: .reverse) private var photos: [ProgressPhoto]
    @AppStorage(SettingsKey.lockPhotos) private var lockPhotos = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var unlocked = false
    @State private var viewing: ProgressPhoto?

    var body: some View {
        Group {
            if lockPhotos && !unlocked {
                ContentUnavailableView {
                    Label("Photos Locked", systemImage: "lock.fill")
                } actions: {
                    Button("Unlock") { authenticate() }.buttonStyle(.borderedProminent)
                }
                .onAppear(perform: authenticate)
            } else {
                ScrollView {
                    Toggle("Require Face ID / passcode", isOn: $lockPhotos).padding()
                    if photos.isEmpty {
                        ContentUnavailableView("No progress photos", systemImage: "camera",
                                               description: Text("Tap + to add photos. They stay private inside RepTrack."))
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 4)], spacing: 4) {
                        ForEach(photos) { p in
                            Button { viewing = p } label: { PhotoThumb(photo: p) }
                                .contextMenu {
                                    Button(role: .destructive) { delete(p) } label: { Label("Delete", systemImage: "trash") }
                                }
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }
        }
        .navigationTitle("Progress Photos")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PhotosPicker(selection: $pickerItems, matching: .images) { Image(systemName: "plus") }
            }
        }
        .onChange(of: pickerItems) { _, items in
            Task { await importItems(items) }
        }
        .sheet(item: $viewing) { p in
            NavigationStack {
                PhotoFull(photo: p)
                    .navigationTitle(p.date.formatted(date: .abbreviated, time: .omitted))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { viewing = nil } }
                        ToolbarItem(placement: .destructiveAction) {
                            Button(role: .destructive) { delete(p); viewing = nil } label: { Image(systemName: "trash") }
                        }
                    }
            }
        }
    }

    private func importItems(_ items: [PhotosPickerItem]) async {
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let name = try? PhotoStore.save(data) else { continue }
            context.insert(ProgressPhoto(fileName: name))
        }
        try? context.save()
        pickerItems = []
    }

    private func delete(_ p: ProgressPhoto) {
        PhotoStore.delete(p.fileName)
        context.delete(p)
        try? context.save()
    }

    private func authenticate() {
        let ctx = LAContext()
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock your progress photos") { ok, _ in
            Task { @MainActor in unlocked = ok }
        }
    }
}

struct PhotoThumb: View {
    let photo: ProgressPhoto

    var body: some View {
        Color.fieldBackground
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                if let image = PhotoImage.load(photo.fileName) {
                    image.resizable().scaledToFill()
                }
            }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                Text(photo.date.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.caption2.weight(.semibold))
                    .padding(4)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 4))
                    .padding(4)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct PhotoFull: View {
    let photo: ProgressPhoto

    var body: some View {
        if let image = PhotoImage.load(photo.fileName) {
            image.resizable().scaledToFit()
        } else {
            ContentUnavailableView("Photo unavailable", systemImage: "photo")
        }
    }
}

enum PhotoImage {
    static func load(_ name: String) -> Image? {
        guard let data = PhotoStore.load(name) else { return nil }
        #if canImport(UIKit)
        return UIImage(data: data).map { Image(uiImage: $0) }
        #else
        return NSImage(data: data).map { Image(nsImage: $0) }
        #endif
    }
}
