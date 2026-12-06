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
