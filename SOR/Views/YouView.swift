import SwiftUI

struct YouView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage(Look.key) private var look = Look.glass.rawValue
    @State private var web: URL?
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var story: Season?

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                HeroPage(color: color) { hero } content: {
                    RowGroup(level: .raised) {
                        Button { model.showHelper = true } label: { RowLabel(title: "Ask the Helper", systemImage: "sparkles", color: Brand.violet) }
                        NavRow(value: YouPage.notifications) { RowLabel(title: "Notifications", systemImage: "bell.badge.fill", color: .red) }
                    }
                    wrapped
                    appearanceCard
                    team
                    RowGroup(title: "Safety", footer: "Long-press a comment, photo or message to report it or block its author. The Board reviews every report.") {
                        NavRow(value: YouPage.blocked) { RowLabel(title: "Blocked People", systemImage: "hand.raised.fill", color: .gray) }
                    }
                    RowGroup(title: "About") {
                        Button { web = AppModel.site.appending(path: "privacy") } label: { RowLabel(title: "Privacy Policy", systemImage: "hand.raised.fill", color: Brand.blue) }
                        Button { web = AppModel.site.appending(path: "support") } label: { RowLabel(title: "Help and Support", systemImage: "questionmark.circle.fill", color: Brand.teal) }
                        LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "").groupRow()
                    }
                    account
                }
                // A change of look rebuilds the screens under the curtain: come back to the picker, not the top
                .task {
                    guard LookCurtain.shared.returnToPicker else { return }
                    LookCurtain.shared.returnToPicker = false
                    try? await Task.sleep(for: .milliseconds(20))
                    proxy.scrollTo("look", anchor: .center)
                }
            }
            .navigationTitle("You") // names the back button
            .navigationDestination(for: WebLink.self) { WebPageView(title: $0.title, path: $0.path) }
            .navigationDestination(for: YouPage.self) { page in
                switch page {
                case .team: TeamView()
                case .boardRoom: BoardRoomView()
                case .analytics: AnalyticsView()
                case .archive: ArchiveView()
                case .helperChats: HelperChatsView()
                case .signupRecords: SignupRecordsView()
                case .notifications: NotificationSettingsView()
                case .reports: ReportsView()
                case .blocked: BlockedPeopleView()
                case .badges: BadgesView()
                case .requireUpdate: RequireUpdateView()
                case .releaseWrapped: ReleaseWrappedView()
                case .online: OnlineNowView()
                case .sendNotification: SendNotificationView()
                case .peopleNotifications: PeopleNotificationsView()
                }
            }
            .sheet(item: $web) { SafariView(url: $0).ignoresSafeArea() }
            .fullScreenCover(item: $story) { WrappedStoryView(season: $0) }
            .onAppear { model.wantReports() }
        }
    }

    // MARK: Who you are

    private var subteams: [Subteam] { (model.profile?.subteamIds ?? []).compactMap { model.subteam($0) } }
    /// Lit in your first subteam's colour
    private var color: Color { subteams.first?.color ?? Brand.blue }

    private var hero: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            HStack(spacing: Space.s2) {
                Avatar(name: model.profile?.name ?? "", photoURL: model.authPhoto, size: Look.isMetal ? 60 : 64)
                    .overlay(Circle().stroke(.white.opacity(Look.isMetal ? 0 : 0.25), lineWidth: 1.5))
                    .metalRing(width: 3)
                HeroTitle(title: model.profile?.name ?? "", detail: model.authEmail)
            }
            FlowLayout(spacing: Space.s1, lineSpacing: Space.s1) {
                chip(model.role.label)
                if let p = model.profile, !p.memberType.isEmpty { chip(p.memberTypeLabel) }
                ForEach(subteams) { chip($0.name, $0.color) }
            }
        }
        .padding(.top, Space.s1)
        .heroSurface(color, "person.fill")
    }

    /// Readable on any hero colour, where a tinted pill isn't
    private func chip(_ text: String, _ dot: Color? = nil) -> some View {
        HStack(spacing: Space.half) {
            if let dot { SubteamDot(color: dot, size: 8) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, Space.tight).padding(.vertical, Space.half)
        .background(.primary.opacity(0.12), in: Capsule())
    }

    // MARK: Cards

    // Your season, wrapped (one per offseason and build season) and the badges you've collected, native
    // (WrappedView, BadgesView). The numbers match the website's You › Wrapped. Only seasons the owners have released.
    @ViewBuilder private var wrapped: some View {
        if !model.wrappedSeasons.isEmpty {
            RowGroup(title: "Wrapped") {
                NavRow(value: YouPage.badges) {
                    HStack(spacing: Space.tight) {
                        IconTile(systemImage: "rosette", color: Brand.violet, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Badges")
                            Text("Collect them across every season").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                ForEach(model.wrappedSeasons) { s in
                    let soFar = model.wrappedRelease(s) == .soFar
                    Button { story = s } label: {
                        HStack(spacing: Space.s1) {
                            RowLabel(title: s.name, systemImage: "trophy.fill", color: Brand.amber)
                            Spacer(minLength: 0)
                            if soFar { Pill(text: "So far", tint: Brand.amber) }
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                    .accessibilityLabel("\(s.name), wrapped\(soFar ? ", so far" : "")")
                }
            }
        }
    }

    private var appearanceCard: some View {
        RowGroup(title: "Appearance", footer: look == Look.metal.rawValue ? "Liquid metal: the website's look. Pearl and graphite, chrome edges, and a moving metal ring on the main buttons." : "Glass: soft colour behind frosted cards.") {
            VStack(spacing: Space.tight) {
                Picker("Theme", selection: $appearance) {
                    Text("Match iPhone").tag("system")
                    Text("Dark").tag("dark")
                    Text("Light").tag("light")
                }
                Picker("Look", selection: Binding(get: { LookCurtain.shared.coming?.rawValue ?? look }, set: { LookCurtain.shared.change(to: Look(rawValue: $0) ?? .glass) })) {
                    Text("Glass").tag(Look.glass.rawValue)
                    Text("Liquid Metal").tag(Look.metal.rawValue)
                }
                .id("look")
            }
            .pickerStyle(.segmented)
            .padding(.vertical, Space.half)
            .groupRow()
        }
    }

    private func count(_ text: String, _ color: Color) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(.white)
            .padding(.horizontal, Space.s1).padding(.vertical, Space.half).background(color, in: Capsule())
    }

    private var team: some View {
        RowGroup(title: "Team") {
            NavRow(value: YouPage.team) {
                RowLabel(title: "Team", systemImage: "person.3.fill", color: Brand.blue)
                if model.isAdmin && !model.pendingPeople.isEmpty { Spacer(minLength: 0); count("\(model.pendingPeople.count) waiting", .red) }
            }
            if model.canSeeBoardRoom { NavRow(value: YouPage.boardRoom) { RowLabel(title: "Board Room", systemImage: "lock.fill", color: Brand.red) } }
            NavRow(value: YouPage.analytics) { RowLabel(title: "Analytics", systemImage: "chart.bar.xaxis", color: Brand.teal) }
            NavRow(value: YouPage.archive) { RowLabel(title: "Archive", systemImage: "archivebox.fill", color: .gray) }
            if model.isHelperReviewer { NavRow(value: YouPage.helperChats) { RowLabel(title: "Helper Chats", systemImage: "sparkles", color: Brand.violet) } }
            if model.isAdmin {
                NavRow(value: YouPage.reports) {
                    RowLabel(title: "Reports", systemImage: "exclamationmark.bubble.fill", color: .orange)
                    if !model.openReports.isEmpty { Spacer(minLength: 0); count("\(model.openReports.count) open", .orange) }
                }
            }
            if model.isOwner {
                NavRow(value: YouPage.online) { RowLabel(title: "Who's Online", systemImage: "dot.radiowaves.left.and.right", color: .green) }
                NavRow(value: YouPage.sendNotification) { RowLabel(title: "Send a Notification", systemImage: "paperplane.fill", color: Brand.blue) }
                NavRow(value: YouPage.peopleNotifications) { RowLabel(title: "People's Notifications", systemImage: "bell.badge.fill", color: .red) }
                NavRow(value: YouPage.requireUpdate) { RowLabel(title: "Require an Update", systemImage: "arrow.down.app.fill", color: Brand.violet) }
                NavRow(value: YouPage.releaseWrapped) { RowLabel(title: "Release Wrapped", systemImage: "trophy.fill", color: Brand.amber) }
            }
            if model.isLead { NavRow(value: YouPage.signupRecords) { RowLabel(title: "Signup Records", systemImage: "doc.text.fill", color: Brand.amber) } }
        }
    }

    private var account: some View {
        RowGroup(footer: model.demo ? "" : "Deleting removes your profile, your private answers and your sign-in. Tasks, comments and attendance you were part of stay with the team's records.") {
            Button(model.demo ? "Leave the Demo" : "Sign Out") { model.signOut() }
            if !model.demo {
                Button(role: .destructive) { confirmDelete = true } label: {
                    HStack { Text("Delete My Account"); if deleting { Spacer(); ProgressView() } }
                }
                .disabled(deleting)
                .confirmationDialog("Delete Your Account?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete My Account", role: .destructive) { delete() }
                } message: {
                    Text("Google will ask you to sign in once more to confirm. You can join again later, but a Board member will need to approve you again.")
                }
            }
        }
    }

    private func delete() {
        deleting = true
        Task {
            do { try await model.deleteAccount() } catch {
                model.toast = "Couldn't delete your account: \(AppModel.friendly(error))"
            }
            deleting = false
        }
    }
}

enum YouPage: Hashable { case team, boardRoom, notifications, analytics, archive, helperChats, signupRecords, reports, blocked, badges, requireUpdate, releaseWrapped, online, sendNotification, peopleNotifications }

struct NotificationSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    var body: some View {
        List {
            if !model.pushAllowed {
                Section {
                    Text("Notifications are off for this app.")
                    Button("Turn them on in Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                }
                .listRowBackground(Color.row)
            }
            Section {
                ForEach(PushKind.allCases.filter { $0 != .team || model.isAdmin || model.role == .pending }) { k in
                    Toggle(isOn: Binding(get: { model.pushOn(k) }, set: { model.setPush(k, $0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(k.label)
                            Text(k.hint).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                Text("Nothing is sent between 9 pm and 8 am except quietly. Slack keeps sending what it sends now.")
            }
            .listRowBackground(Color.row)
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
    }
}
