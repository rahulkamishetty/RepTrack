import SwiftUI
import SwiftData

/// Searchable exercise picker grouped by body part. Supports single or multi selection.
struct ExercisePickerView: View {
    var multiSelect = false
    var onPick: ([Exercise]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var category: String?
    @State private var selected: [Exercise] = []
    @State private var showCreate = false

    private var filtered: [Exercise] {
        exercises.filter { ex in
            (category == nil || ex.primaryMuscle.category == category) &&
            (search.isEmpty || ex.name.localizedCaseInsensitiveContains(search)
             || ex.primaryMuscle.displayName.localizedCaseInsensitiveContains(search)
             || ex.equipment.displayName.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            chip("All", selected: category == nil) { category = nil }
                            ForEach(MuscleGroup.categoryOrder, id: \.self) { c in
                                chip(c, selected: category == c) { category = c }
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
                ForEach(groups, id: \.0) { group, items in
                    Section(group) {
                        ForEach(items) { ex in
                            Button { toggle(ex) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ex.name).foregroundStyle(.primary)
                                        Text("\(ex.primaryMuscle.displayName) · \(ex.equipment.displayName)\(ex.isCustom ? " · Custom" : "")")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if selected.contains(where: { $0.id == ex.id }) {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Search exercises")
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showCreate = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Create custom exercise")
                }
                if multiSelect {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add (\(selected.count))") { onPick(selected); dismiss() }
                            .disabled(selected.isEmpty)
                    }
                }
            }
            .sheet(isPresented: $showCreate) {
                NavigationStack { ExerciseEditorView(exercise: nil) }
            }
        }
    }

    private var groups: [(String, [Exercise])] {
        let grouped = Dictionary(grouping: filtered) { $0.primaryMuscle.category }
        return MuscleGroup.categoryOrder.compactMap { c in grouped[c].map { (c, $0) } }
    }

    private func toggle(_ ex: Exercise) {
        Haptics.tap()
        if multiSelect {
            if let i = selected.firstIndex(where: { $0.id == ex.id }) { selected.remove(at: i) } else { selected.append(ex) }
        } else {
            onPick([ex])
            dismiss()
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(selected ? Color.accentColor : Color.fieldBackground, in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}
