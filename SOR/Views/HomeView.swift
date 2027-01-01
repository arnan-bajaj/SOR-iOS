import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Binding var tab: AppTab
    @State private var openMeeting: CalEvent?
    @State private var sendingHere = false
    @State private var checkingIn = false

    var body: some View {
        NavigationStack {
            HeroPage(color: heroColor) { hero } content: {
                VStack(spacing: Space.s2) {
                    stats
                    if model.demo && !Self.screenshots { demoBanner }
                }
                HomeTimeline()
                // The hero already shows the next meeting unless one is on now
                if let next = nextMeeting, next.id != heroMeeting?.id { nextUp(next) }
                if let comp = model.nextCompetition { competitionCard(comp) }
                comingUp
                myWork
            }
            .navigationDestination(for: TaskItem.self) { TaskDetailView(taskId: $0.id) }
            .navigationDestination(for: WebLink.self) { WebPageView(title: $0.title, path: $0.path) }
            .navigationDestination(for: TasksPage.self) { $0.screen }
            .sheet(item: $openMeeting) { MeetingDetailView(event: $0) }
            .sheet(isPresented: $checkingIn) { CheckInSheet() }
            .refreshable { model.refreshCalendar(force: true) }
        }
    }

    /// The date tile (Next up) and the countdown ring (Next competition) share a width, so the titles beside them line up.
    private static let leadWidth: CGFloat = 64

    // MARK: Header

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        return h < 5 ? "Up late" : h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening"
    }

    /// What Home is about right now: the meeting that's on (or open for check-in), else the next one.
    private var liveMeeting: CalEvent? { model.meetingNow ?? model.openShifts.first?.event }
    private var heroMeeting: CalEvent? { liveMeeting ?? nextMeeting }
    private var heroColor: Color { heroMeeting.map(kindColor) ?? Brand.blue }

    /// Edge to edge, up behind the clock, lit in the meeting's colour. It holds the screen's one big headline.
    private var hero: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            topRow
            if let m = liveMeeting {
                // Ticks every minute, so "Check-in opens at …" turns into the button when the half hour before arrives
                TimelineView(.everyMinute) { _ in heroLive(m) }
            } else if let m = nextMeeting {
                Button { openMeeting = m } label: { heroHeadline(m, eyebrow: "Next up · \(relative(m))") }
                    .buttonStyle(PressableStyle()).foregroundStyle(.primary)
            } else {
                Text("\(greeting), \(model.profile?.firstName ?? "")").type(.display)
            }
        }
        .heroSurface(heroColor, heroMeeting.map(kindSymbol))
    }

    /// Quiet on purpose: the headline below is what should be read first.
    private var topRow: some View {
        HStack(spacing: Space.tight) {
            VStack(alignment: .leading, spacing: Space.half) {
                Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day())).type(.eyebrow).foregroundStyle(.primary.opacity(0.7))
                if heroMeeting != nil {
                    Text("\(greeting), \(model.profile?.firstName ?? "")").type(.heading).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            HelperButton()
            Button { tab = .you } label: {
                Avatar(name: model.profile?.name ?? "", photoURL: model.authPhoto, size: Look.isMetal ? 38 : 44)
                    .overlay(Circle().stroke(.white.opacity(Look.isMetal ? 0 : 0.25), lineWidth: 1.5))
                    .metalRing(width: 3)
            }
            .accessibilityLabel("You")
        }
    }

    private func heroHeadline(_ m: CalEvent, eyebrow: String, live: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            HStack(spacing: Space.s1) {
                if live { Circle().fill(.green).frame(width: 8, height: 8) }
                Text(eyebrow).type(.eyebrow).foregroundStyle(.primary.opacity(0.8))
            }
            Text(m.title).type(.display).lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                .foregroundStyle(Look.isMetal ? AnyShapeStyle(Look.silver) : AnyShapeStyle(.primary))
            HStack(spacing: Space.s1) {
                Image(systemName: m.place.isEmpty ? "video.fill" : "mappin.circle.fill")
                Text(m.place.isEmpty ? (m.service.isEmpty ? m.whenLabel : "\(m.whenLabel) · \(m.service)") : "\(m.whenLabel) · \(m.shortPlace)").multilineTextAlignment(.leading)
                if !live && model.amGoing(m.id) { Label("Going", systemImage: "checkmark.circle.fill").fontWeight(.semibold) }
            }
            .type(.detail).foregroundStyle(.primary.opacity(0.8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    // MARK: Demo

    /// App Store screenshots (launch argument -screenshots, debug builds only) leave out the demo banner.
    private static let screenshots: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-screenshots")
        #else
        return false
        #endif
    }()

    private var demoBanner: some View {
        HStack(spacing: 12) {
            IconTile(systemImage: "theatermasks.fill", color: Brand.amber, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text("This is a demo").font(.subheadline.weight(.semibold))
                Text("Made-up people and tasks. Nothing you change is saved.").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if Look.isMetal {
                Button { model.leaveDemo() } label: { Text("Sign in").font(.subheadline.weight(.medium)).padding(.horizontal, 16).frame(height: 32).metalPill() }
                    .buttonStyle(MetalPressStyle())
            } else {
                Button("Sign in") { model.leaveDemo() }.font(.subheadline.weight(.semibold)).buttonStyle(.bordered)
            }
        }
        .padding(12)
        .glass(16, tint: Brand.amber)
    }

    // MARK: Stats

    private var stats: some View {
        let mine = model.myOpenTasks
        let soon = mine.filter { (Day.until($0.dueDate) ?? 99) <= 3 }.count
        return StatStrip(stats: [
            .init(value: mine.count, label: "My tasks", color: Brand.blue) { tab = .tasks },
            .init(value: soon, label: "Due soon", color: soon > 0 ? Brand.amber : .secondary),
            .init(value: model.myOpenActionItems.count, label: "Action items", color: Brand.teal),
        ])
    }

    // MARK: At a meeting: check in, and "I'm here"

    /// The meeting that's on: one main action (check in when it's open, else I'm here); the other is the quiet button.
    private func heroLive(_ m: CalEvent) -> some View {
        let canCheckIn = model.openShifts.contains { $0.id == m.id }
        let marked = model.myMarks.first { $0.meetingId == m.id }
        let checkInIsMain = canCheckIn && marked == nil
        return VStack(alignment: .leading, spacing: Space.s3) {
            heroHeadline(m, eyebrow: m.startDate > Date() ? "Starting soon" : "Happening now", live: true)
            VStack(alignment: .leading, spacing: Space.s1) {
                if let marked, let st = MarkStatus(rawValue: marked.status) {
                    note("Checked in · \(st.label)", "checkmark.seal.fill")
                } else if canCheckIn {
                    Button { checkingIn = true } label: { heroAction("Scan to check in", "qrcode.viewfinder", main: true) }
                        .buttonStyle(PressableStyle())
                } else if let opens = model.checkInOpens(m) {
                    note("Check-in opens at \(opens.formatted(date: .omitted, time: .shortened))", "clock")
                }
                if model.imHere {
                    note("The team knows you're here", "hand.wave.fill")
                } else {
                    Button {
                        sendingHere = true
                        Task { await model.announceArrival(); sendingHere = false }
                    } label: { heroAction("I'm here, open the door", "hand.wave.fill", main: !checkInIsMain, busy: sendingHere) }
                        .buttonStyle(PressableStyle())
                        .disabled(sendingHere)
                }
            }
        }
    }

    private func note(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(.primary.opacity(0.85)).frame(minHeight: Space.s4)
    }

    @ViewBuilder private func heroAction(_ title: String, _ symbol: String, main: Bool, busy: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
        let label = HStack(spacing: Space.s1) {
            if busy { ProgressView().tint(main && !Look.isMetal ? Color.page : nil) } else { Image(systemName: symbol) }
            Text(title)
        }
        .font(main ? .headline : .subheadline.weight(.semibold))
        .frame(maxWidth: .infinity).frame(minHeight: 48)
        if Look.isMetal {
            if main { label.liquidMetal() } else { label.metalPill() }
        } else if main {
            label.foregroundStyle(Color.page).background(.primary, in: shape)
        } else {
            label.background(.primary.opacity(0.12), in: shape)
        }
    }

    // MARK: Next up

    private var nextMeeting: CalEvent? { model.nextMeeting }

    private func nextUp(_ e: CalEvent) -> some View {
        let c = kindColor(e)
        return Button { openMeeting = e } label: {
            HStack(spacing: 16) {
                VStack(spacing: 0) {
                    Text(e.startDate.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.caption2.weight(.bold)).foregroundStyle(c)
                    Text(e.startDate.formatted(.dateTime.day())).type(.figure)
                    Text(e.startDate.formatted(.dateTime.month(.abbreviated))).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                }
                .frame(width: Self.leadWidth, height: 72)
                .glass(Radius.inner, tint: c, level: .sunken)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Next up · \(relative(e))").type(.eyebrow).foregroundStyle(c)
                    Text(e.title).font(.headline).multilineTextAlignment(.leading).lineLimit(2)
                    HStack(spacing: 8) {
                        Image(systemName: e.place.isEmpty ? "video.fill" : "mappin.circle.fill").foregroundStyle(.secondary)
                        Text(e.place.isEmpty ? (e.service.isEmpty ? e.whenLabel : "\(e.whenLabel) · \(e.service)") : "\(e.whenLabel) · \(e.shortPlace)")
                            .lineLimit(1)
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if model.amGoing(e.id) {
                    Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green).symbolRenderingMode(.hierarchical)
                }
            }
            .padding(16)
            .glass(24, tint: c)
        }
        .buttonStyle(PressableStyle())
        .foregroundStyle(.primary)
    }

    private func relative(_ e: CalEvent) -> String {
        let n = Day.until(e.dayKey) ?? 0
        if n == 0 {
            let mins = Int((e.start - Date().timeIntervalSince1970 * 1000) / 60_000)
            return mins < 60 ? "in \(max(1, mins)) min" : "today"
        }
        return n == 1 ? "tomorrow" : "in \(n) days"
    }

    // MARK: Competition

    private func competitionCard(_ c: CalEvent) -> some View {
        let days = max(0, Day.until(c.dayKey) ?? 0)
        return Button { openMeeting = c } label: {
            HStack(spacing: 16) {
                ZStack {
                    Ring(progress: 1 - Double(min(days, 120)) / 120, color: Brand.red, width: 7)
                    VStack(spacing: -2) {
                        Text("\(days)").type(.title).monospacedDigit().minimumScaleFactor(0.7)
                        Text(days == 1 ? "day" : "days").font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: Self.leadWidth, height: Self.leadWidth)
                VStack(alignment: .leading, spacing: 4) {
                    Label("Next competition", systemImage: "trophy.fill").type(.eyebrow).foregroundStyle(Brand.red)
                    Text(c.title).font(.headline).multilineTextAlignment(.leading)
                    Text(c.startDate.formatted(.dateTime.weekday(.wide).month().day())).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .glass(24, tint: Brand.red)
        }
        .buttonStyle(PressableStyle())
        .foregroundStyle(.primary)
    }

    // MARK: Coming up

    private var comingUp: some View {
        let list = model.upcoming.filter { !$0.allDay && $0.id != nextMeeting?.id && $0.id != model.meetingNow?.id }.prefix(8)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle(text: "Coming up")
                Button("See all") { tab = .meetings }.font(.subheadline.weight(.medium))
            }
            if !model.loaded.contains("calendar") {
                SkeletonRows(count: 1)
            } else if list.isEmpty {
                Text("Nothing else on the calendar.").foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(list)) { e in
                            Button { openMeeting = e } label: { miniMeeting(e) }.buttonStyle(PressableStyle()).foregroundStyle(.primary)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollClipDisabled()
            }
        }
    }

    private func miniMeeting(_ e: CalEvent) -> some View {
        let c = kindColor(e)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(e.startDate.formatted(.dateTime.weekday(.abbreviated).day())).font(.caption.weight(.bold)).foregroundStyle(c)
                Spacer()
                if model.amGoing(e.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.caption) }
                if model.isCancelled(e) { Text("Cancelled").font(.caption2.weight(.bold)).foregroundStyle(.red) }
            }
            Text(e.title).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading).strikethrough(model.isCancelled(e))
            Spacer(minLength: 0)
            Text(e.whenLabel).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(12)
        .frame(width: 160, height: 120, alignment: .topLeading)
        .glass(16, tint: c)
    }

    // MARK: My work

    private var myWork: some View {
        let mine = model.myOpenTasks
        let items = model.myOpenActionItems
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "My work")
            if !model.loaded.contains("tasks") {
                SkeletonRows(count: 3)
            } else if mine.isEmpty {
                HStack(spacing: 12) {
                    IconTile(systemImage: "sparkles", color: Brand.teal, size: 36)
                    Text("Nothing assigned to you right now.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .glass(16)
            } else {
                ForEach(mine) { t in
                    NavigationLink(value: t) { TaskRow(task: t, showBoard: true) }.buttonStyle(.plain)
                }
            }
            if !items.isEmpty {
                SectionTitle(text: "My action items")
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(items) { a in ActionItemRow(item: a) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .glass(16, tint: Brand.teal)
            }
        }
    }
}
