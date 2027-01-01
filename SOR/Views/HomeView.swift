import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Binding var tab: AppTab
    @State private var openMeeting: CalEvent?
    @State private var sendingHere = false
    @State private var checkingIn = false

    var body: some View {
        NavigationStack {
            HeroPage { hero } content: {
                stats
                if model.demo && !Self.screenshots { demoBanner }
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

    /// Edge to edge, up behind the clock, lit in the meeting's colour. It holds the screen's one big headline.
    private var hero: some View {
        RobotHero { topRow } panel: {
            if let m = liveMeeting {
                TimelineView(.everyMinute) { _ in heroLive(m) }
            } else if let m = nextMeeting {
                Button { openMeeting = m } label: { heroHeadline(m, eyebrow: "Next up · \(relative(m))") }
                    .buttonStyle(PressableStyle()).foregroundStyle(.primary)
            } else {
                Text("\(greeting), \(model.profile?.firstName ?? "")").type(.display)
            }
        } tile: {
            if let c = model.nextCompetition { countdown(c) }
        }
    }

    /// The competition, as a small piece of glass over the headline's corner.
    private func countdown(_ c: CalEvent) -> some View {
        let days = max(0, Day.until(c.dayKey) ?? 0)
        return Button { openMeeting = c } label: {
            HStack(spacing: Space.s1) {
                Ring(progress: 1 - Double(min(days, 120)) / 120, color: Brand.red, width: 4).frame(width: 32, height: 32)
                    .overlay { Image(systemName: "trophy.fill").type(.label).foregroundStyle(Brand.red) }
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(days) \(days == 1 ? "day" : "days")").type(.heading).monospacedDigit()
                    Text("to competition").type(.label).foregroundStyle(.secondary)
                }
            }
            .padding(.leading, Space.s1).padding(.trailing, Space.s2).padding(.vertical, Space.s1)
            .glass(Radius.row)
        }
        .buttonStyle(PressableStyle()).foregroundStyle(.primary)
    }

    /// Quiet on purpose: the headline below is what should be read first.
    private var topRow: some View {
        HStack(spacing: Space.tight) {
            VStack(alignment: .leading, spacing: Space.tight) {
                Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day())).type(.eyebrow).foregroundStyle(.primary.opacity(0.7)).optical(.eyebrow)
                if heroMeeting != nil {
                    Text("\(greeting), \(model.profile?.firstName ?? "")").type(.heading).lineLimit(2).optical(.heading)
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
        VStack(alignment: .leading, spacing: Space.s2) {
            HStack(spacing: Space.s1) {
                if live { Circle().fill(.green).frame(width: 8, height: 8) }
                Text(eyebrow).type(.eyebrow).foregroundStyle(.primary.opacity(0.8))
            }
            .optical(.eyebrow)
            Text(m.title).type(.display).lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                .foregroundStyle(Look.isMetal ? AnyShapeStyle(Look.silver) : AnyShapeStyle(.primary)).optical(.display)
            HStack(spacing: Space.s1) {
                Image(systemName: m.place.isEmpty ? "video.fill" : "mappin.circle.fill")
                Text(m.place.isEmpty ? (m.service.isEmpty ? m.whenLabel : "\(m.whenLabel) · \(m.service)") : "\(m.whenLabel) · \(m.shortPlace)").multilineTextAlignment(.leading)
                if !live && model.amGoing(m.id) { Label("Going", systemImage: "checkmark.circle.fill").fontWeight(.semibold) }
            }
            .type(.detail).foregroundStyle(.primary.opacity(0.8)).optical(.detail)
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
            IconTile(systemImage: "theatermasks.fill", color: Brand.amber, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("This is a demo").type(.detail, .semibold)
                Text("Made-up people and tasks. Nothing you change is saved.").type(.label).foregroundStyle(.secondary)
            }
            Spacer()
            if Look.isMetal {
                Button { model.leaveDemo() } label: { Text("Sign in").type(.detail, .medium).padding(.horizontal, 16).frame(height: 32).metalPill() }
                    .buttonStyle(MetalPressStyle())
            } else {
                Button("Sign in") { model.leaveDemo() }.type(.detail, .semibold).buttonStyle(.bordered)
            }
        }
        .padding(Space.s2)
        .glass(Radius.card, tint: Brand.amber)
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
            VStack(alignment: .leading, spacing: Space.s2) {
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
        Label(text, systemImage: symbol).type(.detail, .semibold).foregroundStyle(.primary.opacity(0.85)).optical(.detail)
    }

    @ViewBuilder private func heroAction(_ title: String, _ symbol: String, main: Bool, busy: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
        let label = HStack(spacing: Space.s1) {
            if busy { ProgressView().tint(main && !Look.isMetal ? Color.page : nil) } else { Image(systemName: symbol) }
            Text(title)
        }
        .type(main ? .heading : .detail, .semibold)
        .frame(maxWidth: .infinity).frame(minHeight: 48)
        if Look.isMetal {
            if main { label.liquidMetal() } else { label.metalPill() }
        } else if main {
            label.foregroundStyle(Color.page).background(Color.ink, in: shape)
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
                VStack(spacing: Space.s1) {
                    Text(e.startDate.formatted(.dateTime.weekday(.abbreviated)).uppercased()).type(.label, .bold).foregroundStyle(c).optical(.label)
                    Text(e.startDate.formatted(.dateTime.day())).type(.figure).optical(.figure)
                    Text(e.startDate.formatted(.dateTime.month(.abbreviated))).type(.label, .medium).foregroundStyle(.secondary).optical(.label)
                }
                .frame(width: Self.leadWidth, height: 72)
                .glass(Radius.inner, tint: c, level: .sunken)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Next up · \(relative(e))").type(.eyebrow).foregroundStyle(c)
                    Text(e.title).type(.heading).multilineTextAlignment(.leading).lineLimit(2)
                    WhenWhere(event: e)
                }
                Spacer(minLength: 0)
                if model.amGoing(e.id) {
                    Image(systemName: "checkmark.circle.fill").type(.title, .regular).foregroundStyle(.green).symbolRenderingMode(.hierarchical)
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
                    Ring(progress: 1 - Double(min(days, 120)) / 120, color: Brand.red, width: 7).padding(Space.half) // its stroke is drawn half outside
                    VStack(spacing: -2) {
                        Text("\(days)").type(.title).monospacedDigit().minimumScaleFactor(0.7)
                        Text(days == 1 ? "day" : "days").type(.label, .medium).foregroundStyle(.secondary)
                    }
                }
                .frame(width: Self.leadWidth, height: Self.leadWidth)
                VStack(alignment: .leading, spacing: 4) {
                    Label("Next competition", systemImage: "trophy.fill").type(.eyebrow).foregroundStyle(Brand.red)
                    Text(c.title).type(.heading).multilineTextAlignment(.leading)
                    Text(c.startDate.formatted(.dateTime.weekday(.wide).month().day())).type(.detail).foregroundStyle(.secondary)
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
        return PageSection(title: "Coming up") {
            Button("See all") { tab = .meetings }.type(.detail, .medium)
        } content: {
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
                }
                .scrollClipDisabled()
            }
        }
    }

    private func miniMeeting(_ e: CalEvent) -> some View {
        let c = kindColor(e)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(e.startDate.formatted(.dateTime.weekday(.abbreviated).day())).type(.label, .bold).foregroundStyle(c)
                Spacer()
                if model.amGoing(e.id) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).type(.label) }
                if model.isCancelled(e) { Text("Cancelled").type(.label, .bold).foregroundStyle(.red) }
            }
            Text(e.title).type(.detail, .semibold).lineLimit(2).multilineTextAlignment(.leading).strikethrough(model.isCancelled(e))
                .frame(maxHeight: .infinity, alignment: .top)
            Text(e.whenLabel).type(.label).foregroundStyle(.secondary).lineLimit(1)
        }
        .optical(.label)
        .padding(Space.s2)
        .frame(width: 168, height: 128, alignment: .topLeading)
        .glass(16, tint: c)
    }

    // MARK: My work

    @ViewBuilder private var myWork: some View {
        let mine = model.myOpenTasks
        let items = model.myOpenActionItems
        PageSection("My work") {
            if !model.loaded.contains("tasks") {
                SkeletonRows(count: 3)
            } else if mine.isEmpty {
                HStack(spacing: 12) {
                    IconTile(systemImage: "sparkles", color: Brand.teal, size: 40)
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
        }
        if !items.isEmpty {
            PageSection("My action items") {
                VStack(alignment: .leading, spacing: Space.s2) {
                    ForEach(items) { a in ActionItemRow(item: a) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Space.s2)
                .glass(Radius.card, tint: Brand.teal)
            }
        }
    }
}
