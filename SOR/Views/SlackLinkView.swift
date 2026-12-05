import SwiftUI

/// The website's Link your Slack screen: shown instead of the app until the bot links your Slack account.
struct SlackLinkView: View {
    @Environment(AppModel.self) private var model
    @State private var code = ""
    @State private var exp = 0
    @State private var failed = false
    @State private var now = Date()

    private var command: String { code.isEmpty ? "" : "/tasks link \(code.prefix(4))-\(code.suffix(4))" }
    private var expired: Bool { !code.isEmpty && Int(now.timeIntervalSince1970 * 1000) > exp }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 18) {
                    Image("Logo").resizable().scaledToFit().frame(width: 72, height: 72).clipShape(Circle()).padding(.top, 40)
                    Text("Link your Slack account").font(.title.weight(.bold)).multilineTextAlignment(.center)
                    Text("Students sign up for meetings in Slack: react to the week's post in #meeting-signups with a meeting's emoji and it shows up here. For Slack to work, the board needs to know which Slack account is yours.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("1. Open Slack and go to any channel, or a message to **@Team Board**.")
                        Text("2. Send this:")
                    }
                    .font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)

                    if failed {
                        Text("Couldn't make a code. The board's database rules may not be published yet. Try again in a minute.")
                            .font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
                        Button("Try again") { makeCode() }.buttonStyle(.bordered)
                    } else if expired {
                        Text("That code expired.").foregroundStyle(.secondary)
                        Button("New code") { makeCode() }.buttonStyle(.borderedProminent)
                    } else if !code.isEmpty {
                        Button {
                            UIPasteboard.general.string = command
                            model.toast = "Copied. Paste it in Slack and send."
                        } label: {
                            HStack(spacing: 10) {
                                Text(command).font(.system(.headline, design: .monospaced))
                                Image(systemName: "doc.on.doc").foregroundStyle(Color.accentColor)
                            }
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .glass(14)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Copies it")
                        if let slack = URL(string: "slack://open") {
                            Link(destination: slack) { Label("Open Slack", systemImage: "arrow.up.forward.app") }
                        }
                        HStack(spacing: 8) { ProgressView(); Text("Waiting for Slack… This closes by itself.") }
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 8) { ProgressView(); Text("Making your code…") }.font(.footnote).foregroundStyle(.secondary)
                    }

                    VStack(spacing: 6) {
                        HStack(spacing: 4) {
                            Text("Codes last 15 minutes.")
                            if !code.isEmpty && !expired && !failed { Button("New code") { makeCode() }.font(.caption) }
                        }
                        Text("Not in the team Slack? Ask a lead to add you.")
                    }
                    .font(.caption).foregroundStyle(.tertiary)

                    if model.profile?.memberType == "parent" {
                        Button("Skip for now") { model.slackLinkShown = false; model.slackLinkSkipped = true }
                    }
                    Button("Sign out") { model.slackLinkShown = false; model.signOut() }.foregroundStyle(.secondary)
                }
                .padding(24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            model.slackLinkShown = true
            if code.isEmpty { makeCode() }
        }
        // the code expires while the screen is open: offer a new one
        .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { now = $0 }
    }

    /// Shown right away; Firestore answers the write once the server has it, which can be slow just after sign-in.
    private func makeCode() {
        let c = AppModel.newSlackLinkCode()
        let at = Int(Date().timeIntervalSince1970 * 1000)
        code = c
        exp = at + AppModel.slackLinkCodeMs
        failed = false
        now = Date()
        Task {
            do { try await model.saveSlackLinkCode(c, at: at) } catch {
                print("slackLinkCodes:", error.localizedDescription)
                if code == c { failed = true }
            }
        }
    }
}
