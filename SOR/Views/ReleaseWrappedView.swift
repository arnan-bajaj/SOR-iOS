import SwiftUI

/// You › Release Wrapped (the two owners only): which seasons' Wrapped everyone can see, and whether it's "so far" or overall.
struct ReleaseWrappedView: View {
    @Environment(AppModel.self) private var model
    /// What was picked here and not saved yet, by season
    @State private var picked: [String: WrappedRelease?] = [:]
    @State private var preview: Season?
    @State private var busy = false

    private func choice(_ s: Season) -> WrappedRelease? { picked[s.id] ?? model.wrappedRelease(s) }
    private var changes: [String: WrappedRelease?] {
        var out: [String: WrappedRelease?] = [:]
        for s in model.begunSeasons where choice(s) != model.wrappedRelease(s) { out.updateValue(choice(s), forKey: s.id) }
        return out
    }

    var body: some View {
        List {
            ForEach(model.begunSeasons) { s in
                Section(s.name) {
                    Picker(s.name, selection: Binding(get: { choice(s) }, set: { picked.updateValue($0, forKey: s.id) })) {
                        Text("Off").tag(WrappedRelease?.none)
                        ForEach(WrappedRelease.allCases, id: \.self) { Text($0.label).tag(WrappedRelease?.some($0)) }
                    }
                    .pickerStyle(.segmented)
                    Button("Preview") { preview = s }
                }
            }
            Section {
                Button { save() } label: { HStack { Text("Save"); if busy { Spacer(); ProgressView() } } }
                    .disabled(busy || changes.isEmpty)
            } footer: {
                Text("This is what everyone sees on You, on the website and in the apps. So far says the season isn't over yet. Overall reads as the finished season. Badges count only the seasons that are out. Only Arnan and Rishik can do this.")
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Release Wrapped")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $preview) { s in
            WrappedStoryView(season: s, preview: choice(s) ?? (model.isStillGoing(s) ? .soFar : .overall))
        }
    }

    private func save() {
        busy = true
        Task {
            do {
                try await model.releaseWrapped(changes)
                picked = [:]
                model.toast = "Saved. Everyone sees it now."
            } catch { model.toast = AppModel.friendly(error) }
            busy = false
        }
    }
}
