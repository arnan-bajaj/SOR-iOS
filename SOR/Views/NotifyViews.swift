import SwiftUI

/// You › Send a Notification (the two owners only).
struct SendNotificationView: View {
    @Environment(AppModel.self) private var model
    @State private var title = ""
    @State private var message = ""
    @State private var everyone = true
    @State private var picked: Set<String> = []
    @State private var picking = false
    @State private var confirm = false
    @State private var busy = false

    var body: some View {
        List {
            Section {
                TextField("Title", text: $title)
                TextField("Message", text: $message, axis: .vertical).lineLimit(3...8)
            } header: { Text("Notification") } footer: {
                Text("Long messages are cut off on the lock screen. Between 9 pm and 8 am it arrives without a sound.")
            }
            Section("Who Gets It") {
                Picker("Who gets it", selection: $everyone) {
                    Text("Everyone").tag(true)
                    Text("Choose People").tag(false)
                }
                .pickerStyle(.segmented).labelsHidden()
                if !everyone {
                    Button { picking = true } label: {
                        LabeledContent("People", value: picked.isEmpty ? "None" : "\(picked.count)")
                    }
                }
            }
            Section {
                Button { confirm = true } label: { HStack { Text("Send"); if busy { Spacer(); ProgressView() } } }
                    .disabled(busy || !valid)
                    // On the button, so the question comes up from it (on the whole form it floats mid-screen)
                    .confirmationDialog(everyone ? "Send this to everyone on the team?" : "Send this to \(picked.count) \(picked.count == 1 ? "person" : "people")?",
                                        isPresented: $confirm, titleVisibility: .visible) {
                        Button("Send") { send() }
                    }
            } footer: { Text("People who turned off Team Announcements, or notifications for the app, won't get it.") }
            if !model.broadcasts.isEmpty {
                Section("Sent") {
                    ForEach(model.broadcasts) { b in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(b.title).font(.body.weight(.medium))
                            Text(b.body).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                            Text("\(b.statusLabel) · \(b.byName) · \(Date(timeIntervalSince1970: b.at / 1000).formatted(.dateTime.month().day().hour().minute()))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Send a Notification")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.wantBroadcasts() }
        .sheet(isPresented: $picking) { PickPeopleView(picked: $picked) }
    }

    private func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { !clean(title).isEmpty && !clean(message).isEmpty && clean(title).count <= 100 && clean(message).count <= 500 && (everyone || !picked.isEmpty) }

    private func send() {
        busy = true
        Task {
            do {
                try await model.sendBroadcast(title: clean(title), body: clean(message), uids: everyone ? [] : Array(picked))
                title = ""; message = ""
                model.toast = "On its way."
            } catch { model.toast = AppModel.friendly(error) }
            busy = false
        }
    }
}

private struct PickPeopleView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Binding var picked: Set<String>
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List(model.notifiablePeople.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { p in
                Button { if picked.contains(p.id) { picked.remove(p.id) } else { picked.insert(p.id) } } label: {
                    HStack(spacing: 12) {
                        Avatar(name: p.name, photoURL: p.photoURL, size: 32)
                        Text(p.name).foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: picked.contains(p.id) ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundStyle(picked.contains(p.id) ? Color.accentColor : .secondary)
                    }
                }
                .accessibilityAddTraits(picked.contains(p.id) ? .isSelected : [])
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search people")
            .scrollContentBackground(.hidden)
            .appBackground()
            .navigationTitle("Choose People")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) } }
        }
    }
}

/// You › People's Notifications (the two owners only): what each person gets, and switches to change it.
struct PeopleNotificationsView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""

    var body: some View {
        let people = model.notifiablePeople.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        List(people) { p in
            NavigationLink(value: p) {
                HStack(spacing: 12) {
                    Avatar(name: p.name, photoURL: p.photoURL, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name)
                        Text(summary(p)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "Search people")
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("People's Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Person.self) { PersonNotificationsView(person: $0) }
        .onAppear { model.wantPresence() }
        .onDisappear { model.dropPresence() }
    }

    private func summary(_ p: Person) -> String {
        let off = PushKind.allCases.filter { !p.wantsPush($0) }.count
        let kinds = off == 0 ? "All kinds on" : "\(off) of \(PushKind.allCases.count) kinds off"
        guard let phone = model.presence.first(where: { $0.id == p.id }) else { return "\(kinds) · App not seen yet" }
        return phone.push ? kinds : "Off on their phone · \(kinds)"
    }
}

private struct PersonNotificationsView: View {
    @Environment(AppModel.self) private var model
    let person: Person

    var body: some View {
        let p = model.person(person.id) ?? person
        let phone = model.presence.first { $0.id == p.id }
        List {
            Section {
                LabeledContent("Allowed on their phone", value: phone.map { $0.push ? "Yes" : "No" } ?? "Not known")
            } footer: {
                Text("Only they can change this one, in their phone's Settings. If it's off, nothing below arrives.")
            }
            Section("What They Get") {
                ForEach(PushKind.allCases) { k in
                    Toggle(isOn: Binding(get: { p.wantsPush(k) }, set: { model.setPush(k, $0, for: p) })) {
                        Text(k.label)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle(p.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
