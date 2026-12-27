import SwiftUI

/// Shown instead of the app when an owner has required a newer version than this one.
struct UpdateRequiredView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        let r = model.updateRequest
        ZStack {
            AppBackground()
            VStack(spacing: 14) {
                Image(systemName: "arrow.down.app.fill").font(.system(size: 52)).foregroundStyle(Brand.blue)
                Text("Update required").font(.title2.bold())
                Text(r.message.isEmpty ? "Please update the SOR Team Board to keep using it." : r.message)
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                Text("You have \(AppModel.appVersion). You need \(r.minIos) or newer.").font(.footnote).foregroundStyle(.secondary)
                if !r.byName.isEmpty { Text("Update published by \(r.byName)").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                Button {
                    openURL(URL(string: r.iosUrl.isEmpty ? AppModel.appStoreURL : r.iosUrl) ?? AppModel.site)
                } label: { Text("Update").frame(maxWidth: 240) }
                    .buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 6)
                if model.isOwner {
                    Button("Cancel this request", role: .destructive) { Task { await model.clearUpdateRequest() } }
                        .padding(.top, 10)
                    Text("Only you two see this button.").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .padding(32)
        }
    }
}

/// You › Require an update (the two owners only).
struct RequireUpdateView: View {
    @Environment(AppModel.self) private var model
    @State private var ios = ""
    @State private var android = ""
    @State private var message = ""
    @State private var iosUrl = ""
    @State private var androidUrl = ""
    @State private var loaded = false
    @State private var busy = false
    @State private var confirm = false

    var body: some View {
        let r = model.updateRequest
        List {
            Section {
                if r.active {
                    Label("Active: iPhone \(r.minIos), Android \(r.minAndroid)", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    if !r.byName.isEmpty { Text("Requested by \(r.byName)").font(.footnote).foregroundStyle(.secondary) }
                    Button("Cancel the Request", role: .destructive) { Task { await model.clearUpdateRequest() } }
                } else {
                    Text("No update is required right now.").foregroundStyle(.secondary)
                }
            }
            Section {
                LabeledContent("iPhone") { TextField("1.0.3", text: $ios).multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation).autocorrectionDisabled() }
                LabeledContent("Android") { TextField("1.0.3", text: $android).multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation).autocorrectionDisabled() }
            } header: { Text("Oldest version allowed") } footer: {
                Text("This copy is \(AppModel.appVersion). Anyone on an older version sees an Update screen and can't use the app until they update. Leave a platform's version as it is to not bother it.")
            }
            Section("Where the Update button goes") {
                TextField("iPhone link (App Store)", text: $iosUrl).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                TextField("Android link (APK download)", text: $androidUrl).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
            }
            Section("Message (optional)") { TextField("What's new, or why", text: $message, axis: .vertical) }
            Section {
                Button { confirm = true } label: { HStack { Text("Require This Update"); if busy { Spacer(); ProgressView() } } }
                    .disabled(busy || !valid)
                    // On the button, so the question comes up from it (on the whole form it floats mid-screen)
                    .confirmationDialog("Lock everyone below these versions out until they update?", isPresented: $confirm, titleVisibility: .visible) {
                        Button("Require update", role: .destructive) { send() }
                    }
            } footer: { Text("Make sure the new version is already available to download first. Only you and Rishik can do this.") }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Require an Update")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let r = model.updateRequest
            ios = r.minIos.isEmpty ? AppModel.appVersion : r.minIos
            android = r.minAndroid.isEmpty ? AppModel.appVersion : r.minAndroid
            message = r.message; iosUrl = r.iosUrl; androidUrl = r.androidUrl
            if androidUrl.isEmpty { androidUrl = AppModel.apkURL }
            if iosUrl.isEmpty { iosUrl = AppModel.appStoreURL }
        }
    }

    private var valid: Bool {
        func ok(_ s: String) -> Bool { !s.isEmpty && s.split(separator: ".").allSatisfy { Int($0) != nil } }
        return ok(ios.trimmingCharacters(in: .whitespaces)) && ok(android.trimmingCharacters(in: .whitespaces))
            && URL(string: iosUrl) != nil && URL(string: androidUrl) != nil
    }

    private func send() {
        busy = true
        Task {
            do {
                try await model.requestUpdate(minIos: ios.trimmingCharacters(in: .whitespaces), minAndroid: android.trimmingCharacters(in: .whitespaces),
                                              message: message, iosUrl: iosUrl, androidUrl: androidUrl)
                model.toast = "Update required."
            } catch { model.toast = AppModel.friendly(error) }
            busy = false
        }
    }
}

/// You › Who's Online (the two owners only): who has the app open now, who was here and when, which phone, and who hasn't got it.
struct OnlineNowView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { ctx in
            let now = ctx.date.timeIntervalSince1970 * 1000
            let on = model.presence.filter { $0.isOnNow(now) }
            let earlier = model.presence.filter { !$0.isOnNow(now) }
            let seen = Set(model.presence.map(\.id))
            let missing = model.users.filter { $0.role.rank >= Role.viewer.rank && !seen.contains($0.id) }.sorted { $0.name < $1.name }
            let today = Day.iso()
            List {
                Section("Summary") {
                    LabeledContent("On now", value: "\(on.count)")
                    LabeledContent("Opened today", value: "\(model.presence.filter { ($0.days[today] ?? 0) > 0 }.count)")
                    LabeledContent("Have the app", value: "\(model.presence.count)")
                    LabeledContent("iPhone / Android", value: "\(model.presence.filter { $0.platform == "ios" }.count) / \(model.presence.filter { $0.platform != "ios" }.count)")
                    LabeledContent("Notifications on", value: "\(model.presence.filter(\.push).count)")
                    LabeledContent("Not seen yet", value: "\(missing.count)")
                }
                Section("On Now (\(on.count))") {
                    if !model.loaded.contains("presence") { SkeletonRows(count: 3) }
                    else if on.isEmpty { Text("Nobody right now.").foregroundStyle(.secondary) }
                    ForEach(on) { row($0, live: true) }
                }
                if !earlier.isEmpty {
                    Section("Last Online") { ForEach(earlier) { row($0, live: false) } }
                }
                if !missing.isEmpty {
                    Section {
                        ForEach(missing) { Text($0.name).foregroundStyle(.secondary) }
                    } header: { Text("Haven't Opened This Version (\(missing.count))") } footer: {
                        Text("Approved people with no activity from the app. They may not have it installed, or may be on a build before 1.0.3, which doesn't report.")
                    }
                }
                if earlier.contains(where: { !$0.reportsMinutes }) {
                    Section {} footer: {
                        Text("Phones marked older version (before 1.1.3) only report when the app opens: their last online, version and phone stay right, but they don't add minutes, and they show as on for a few minutes after each open.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .appBackground()
        .navigationTitle("Who's Online")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: PresenceEntry.self) { PresenceDetailView(entry: $0) }
        .onAppear { model.wantPresence() }
        .onDisappear { model.dropPresence() }
    }

    private func row(_ p: PresenceEntry, live: Bool) -> some View {
        NavigationLink(value: p) {
            HStack(spacing: 12) {
                Circle().fill(live ? Color.green : Color.gray.opacity(0.4)).frame(width: 9, height: 9)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name.isEmpty ? "Someone" : p.name)
                    Text("\(p.platformLabel) \(p.version)\(p.reportsMinutes ? "" : " · older version")").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if !live { Text(Date(timeIntervalSince1970: p.lastSeen / 1000), style: .relative).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

struct PresenceDetailView: View {
    @Environment(AppModel.self) private var model
    let entry: PresenceEntry

    var body: some View {
        let p = model.presence.first { $0.id == entry.id } ?? entry
        let recent = (0..<14).map { i -> (String, Int) in
            let d = Day.iso(Date().addingTimeInterval(-Double(i) * 86400)); return (d, p.days[d] ?? 0)
        }
        List {
            Section {
                LabeledContent("Status", value: p.isOnNow(Double(nowMs)) ? "Online now" : "Offline")
                    .onAppear { model.wantPresence() }
                    .onDisappear { model.dropPresence() }
                LabeledContent("Last seen") { Text(Date(timeIntervalSince1970: p.lastSeen / 1000), format: .dateTime.month().day().hour().minute()) }
                LabeledContent("Platform", value: p.platformLabel)
                LabeledContent("App version", value: p.build.isEmpty ? p.version : "\(p.version) (\(p.build))")
                LabeledContent("Device", value: p.device.isEmpty ? "—" : p.device)
                LabeledContent("System", value: p.os.isEmpty ? "—" : p.os)
                LabeledContent("Notifications", value: p.push ? "On" : "Off")
            }
            Section {
                LabeledContent("Times opened", value: "\(p.opens)")
                LabeledContent("Days active", value: "\(p.daysActive)")
                LabeledContent("Total time", value: "\(p.totalMinutes / 60) h \(p.totalMinutes % 60) min")
            } header: { Text("Activity") } footer: {
                if !p.reportsMinutes { Text("This phone is on \(p.version.isEmpty ? "an older version" : p.version), which only reports when the app opens; minutes count again once it updates to 1.1.3 or later.") }
            }
            Section("Last 14 Days (minutes open)") {
                ForEach(recent, id: \.0) { d, m in
                    HStack {
                        Text(d).font(.subheadline.monospacedDigit())
                        Spacer()
                        Text(m == 0 ? "—" : "\(m)").foregroundStyle(.secondary)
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
