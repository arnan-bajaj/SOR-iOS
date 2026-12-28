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
            List {
                Section {
                    HStack(spacing: 16) {
                        Avatar(name: model.profile?.name ?? "", photoURL: model.authPhoto, size: Look.isMetal ? 60 : 64)
                            .metalRing(width: 3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(model.profile?.name ?? "").font(.title3.weight(.semibold))
                            Text(model.authEmail).font(.subheadline).foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                Pill(text: model.role.label, tint: .accentColor)
                                if let p = model.profile, !p.memberType.isEmpty { Pill(text: p.memberTypeLabel) }
                            }
                        }
                    }
                    .padding(.vertical, 6)
                    if let ids = model.profile?.subteamIds, !ids.isEmpty {
                        FlowLayout(spacing: 12) {
                            ForEach(ids.compactMap { model.subteam($0) }) { s in
                                HStack(spacing: 5) { SubteamDot(color: s.color, size: 8); Text(s.name) }.font(.subheadline)
                            }
                        }
                    }
                }

                Section {
                    Button { model.showHelper = true } label: { RowLabel(title: "Ask the Helper", systemImage: "sparkles", color: Brand.violet) }
                        .foregroundStyle(.primary)
                    NavigationLink(value: YouPage.notifications) { RowLabel(title: "Notifications", systemImage: "bell.badge.fill", color: .red) }
                }

                // Your season, wrapped (one per offseason and build season) and the badges you've collected, native
                // (WrappedView, BadgesView). The numbers match the website's You › Wrapped. Only seasons the owners have released.
                if !model.wrappedSeasons.isEmpty {
                    Section("Wrapped") {
                        NavigationLink(value: YouPage.badges) {
                            HStack(spacing: 12) {
                                IconTile(systemImage: "rosette", color: Brand.violet, size: 30)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Badges")
                                    Text("Collect them across every season").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        ForEach(model.wrappedSeasons) { s in
                            Button { story = s } label: {
                                HStack {
                                    RowLabel(title: s.name, systemImage: "trophy.fill", color: Brand.amber)
                                    Spacer()
                                    if model.wrappedRelease(s) == .soFar {
                                        Text("So far").font(.caption.weight(.semibold)).foregroundStyle(Brand.amber)
                                            .padding(.horizontal, 8).padding(.vertical, 3).background(Brand.amber.opacity(0.15), in: Capsule())
                                    }
                                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                                }
                            }
                            .foregroundStyle(.primary)
                            .accessibilityLabel("\(s.name), wrapped\(model.wrappedRelease(s) == .soFar ? ", so far" : "")")
                        }
                    }
                }

                Section {
                    Picker("Theme", selection: $appearance) {
                        Text("Match iPhone").tag("system")
                        Text("Dark").tag("dark")
                        Text("Light").tag("light")
                    }
                    .pickerStyle(.segmented)
                    Picker("Look", selection: Binding(get: { LookCurtain.shared.coming?.rawValue ?? look }, set: { LookCurtain.shared.change(to: Look(rawValue: $0) ?? .glass) })) {
                        Text("Glass").tag(Look.glass.rawValue)
                        Text("Liquid Metal").tag(Look.metal.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .id("look")
                } header: { Text("Appearance") } footer: {
                    Text(look == Look.metal.rawValue ? "Liquid metal: the website's look. Pearl and graphite, chrome edges, and a moving metal ring on the main buttons." : "Glass: soft colour behind frosted cards.")
                }

                Section("Team") {
                    NavigationLink(value: YouPage.team) {
                        HStack {
                            RowLabel(title: "Team", systemImage: "person.3.fill", color: Brand.blue)
                            if model.isAdmin && !model.pendingPeople.isEmpty {
                                Spacer()
                                Text("\(model.pendingPeople.count) waiting").font(.caption.weight(.semibold)).foregroundStyle(.white)
                                    .padding(.horizontal, 8).padding(.vertical, 3).background(.red, in: Capsule())
                            }
                        }
                    }
                    if model.canSeeBoardRoom {
                        NavigationLink(value: YouPage.boardRoom) { RowLabel(title: "Board Room", systemImage: "lock.fill", color: Brand.red) }
                    }
                    NavigationLink(value: YouPage.analytics) { RowLabel(title: "Analytics", systemImage: "chart.bar.xaxis", color: Brand.teal) }
                    NavigationLink(value: YouPage.archive) { RowLabel(title: "Archive", systemImage: "archivebox.fill", color: .gray) }
                    if model.isHelperReviewer {
                        NavigationLink(value: YouPage.helperChats) { RowLabel(title: "Helper Chats", systemImage: "sparkles", color: Brand.violet) }
                    }
                    if model.isAdmin {
                        NavigationLink(value: YouPage.reports) {
                            HStack {
                                RowLabel(title: "Reports", systemImage: "exclamationmark.bubble.fill", color: .orange)
                                if !model.openReports.isEmpty {
                                    Spacer()
                                    Text("\(model.openReports.count) open").font(.caption.weight(.semibold)).foregroundStyle(.white)
                                        .padding(.horizontal, 8).padding(.vertical, 3).background(.orange, in: Capsule())
                                }
                            }
                        }
                    }
                    if model.isOwner {
                        NavigationLink(value: YouPage.online) { RowLabel(title: "Who's Online", systemImage: "dot.radiowaves.left.and.right", color: .green) }
                        NavigationLink(value: YouPage.sendNotification) { RowLabel(title: "Send a Notification", systemImage: "paperplane.fill", color: Brand.blue) }
                        NavigationLink(value: YouPage.peopleNotifications) { RowLabel(title: "People's Notifications", systemImage: "bell.badge.fill", color: .red) }
                        NavigationLink(value: YouPage.requireUpdate) { RowLabel(title: "Require an Update", systemImage: "arrow.down.app.fill", color: Brand.violet) }
                        NavigationLink(value: YouPage.releaseWrapped) { RowLabel(title: "Release Wrapped", systemImage: "trophy.fill", color: Brand.amber) }
                    }
                    if model.isLead {
                        NavigationLink(value: YouPage.signupRecords) { RowLabel(title: "Signup Records", systemImage: "doc.text.fill", color: Brand.amber) }
                    }
                }

                Section {
                    NavigationLink(value: YouPage.blocked) { RowLabel(title: "Blocked People", systemImage: "hand.raised.fill", color: .gray) }
                } header: { Text("Safety") } footer: {
                    Text("Long-press a comment, photo or message to report it or block its author. The Board reviews every report.")
                }

                Section("About") {
                    Button { web = AppModel.site.appending(path: "privacy") } label: { RowLabel(title: "Privacy Policy", systemImage: "hand.raised.fill", color: Brand.blue) }
                    Button { web = AppModel.site.appending(path: "support") } label: { RowLabel(title: "Help and Support", systemImage: "questionmark.circle.fill", color: Brand.teal) }
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                }

                Section {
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
                } footer: {
                    Text("Deleting removes your profile, your private answers and your sign-in. Tasks, comments and attendance you were part of stay with the team's records.")
                }
            }
            .scrollContentBackground(.hidden)
            // A change of look rebuilds the screens under the curtain: come back to the picker, not the top
            .task {
                guard LookCurtain.shared.returnToPicker else { return }
                LookCurtain.shared.returnToPicker = false
                try? await Task.sleep(for: .milliseconds(20))
                proxy.scrollTo("look", anchor: .center)
            }
            }
            .appBackground()
            .navigationTitle("You")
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
