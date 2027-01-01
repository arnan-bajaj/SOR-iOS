import SwiftUI

/// Meetings: Calendar, Signups, Attendance and Agendas, the same four pages as the website's Meetings tab.
struct MeetingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case calendar = "Calendar", signups = "Signups", attendance = "Attendance", agendas = "Agendas"
        var id: String { rawValue }
    }
    @Environment(AppModel.self) private var model
    @State private var page: Page = .calendar
    @State private var open: CalEvent?

    var body: some View {
        NavigationStack {
            // One scroll view for the four pages, so the hero and its picker stay put while the page under them changes
            HeroPage {
                TabHero(eyebrow: model.currentSeason.name, title: "Meetings", detail: nextLine) {
                    Picker("Page", selection: $page) {
                        ForEach(Page.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            } content: {
                switch page {
                case .calendar: CalendarPage(open: $open)
                case .signups: SignupsPage(open: $open)
                case .attendance: AttendancePage()
                case .agendas: AgendasPage()
                }
            }
            .refreshable { model.refreshCalendar(force: true) }
            .navigationTitle("Meetings") // names the back button
            .navigationDestination(for: Agenda.self) { AgendaDetailView(agenda: $0) }
            .navigationDestination(for: YouPage.self) { _ in AnalyticsView() }
            .navigationDestination(for: WebLink.self) { WebPageView(title: $0.title, path: $0.path) }
            .navigationDestination(for: TaskItem.self) { TaskDetailView(taskId: $0.id) }
            .sheet(item: $open) { MeetingDetailView(event: $0) }
            .onChange(of: model.requestedMeetingsPage) { _, _ in takeRequestedPage() }
            .onAppear { takeRequestedPage() }
            #if DEBUG
            .onAppear {
                let args = ProcessInfo.processInfo.arguments
                if let i = args.firstIndex(of: "-page"), i + 1 < args.count, let p = Page.allCases.first(where: { $0.rawValue.lowercased() == args[i + 1] }) { page = p }
            }
            #endif
        }
    }
}

extension MeetingsView {
    /// The meeting that's on, else the next one; the page is lit in its colour, like Home
    fileprivate var shown: CalEvent? { model.meetingNow ?? model.openShifts.first?.event ?? model.nextMeeting }
    fileprivate var nextLine: String {
        guard let m = shown else { return "Nothing else on the calendar" }
        if m.start <= Date().timeIntervalSince1970 * 1000 { return "On now: \(m.title)" }
        let n = Day.until(m.dayKey) ?? 0
        return "Next: \(m.title), \(n <= 0 ? "today" : n == 1 ? "tomorrow" : "in \(n) days")"
    }
    fileprivate func takeRequestedPage() {
        if let name = model.requestedMeetingsPage, let p = Page(rawValue: name) { page = p }
        model.requestedMeetingsPage = nil
    }
}

/// A website page to open inside the app.
struct WebLink: Hashable {
    let title: String
    let path: String
}

// MARK: - Calendar

/// A month at a glance; tap a day for its meetings.
struct CalendarPage: View {
    @Environment(AppModel.self) private var model
    @Binding var open: CalEvent?
    @State private var month = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date()))!
    @State private var selected = Day.iso()

    private var cal: Calendar { Calendar.current }

    var body: some View {
        monthGrid
        let list = model.events.filter { $0.dayKey == selected || ($0.allDay && covers($0, selected)) }
        let heading = dayHeading(selected)
            PageSection(title: heading.title) {
                Text(heading.date).type(.detail).foregroundStyle(.secondary)
            } content: {
                if !model.loaded.contains("calendar") { SkeletonRows(count: 2) }
                else if list.isEmpty { EmptyNote(systemImage: "calendar", title: "Nothing on the calendar", detail: selected == Day.iso() ? "No meetings today." : "No meetings on this day.") }
                ForEach(list) { e in
                    Button { open = e } label: { MeetingRow(event: e) }.buttonStyle(.plain)
                }
            }
    }

    private func covers(_ e: CalEvent, _ day: String) -> Bool {
        guard let d = Day.date(day) else { return false }
        let ms = d.timeIntervalSince1970 * 1000
        // all-day events are stored at UTC midnight: compare by day keys
        let last = Day.iso(Date(timeIntervalSince1970: (e.end - TeamCalendar.day) / 1000 + 43200))
        return e.dayKey <= day && day <= last && ms >= 0
    }

    private func dayHeading(_ iso: String) -> (title: String, date: String) {
        guard let d = Day.date(iso) else { return (iso, "") }
        let n = Day.until(iso) ?? 99, day = d.formatted(.dateTime.weekday(.wide))
        return n == 0 || n == 1 ? (n == 0 ? "Today" : "Tomorrow", d.formatted(.dateTime.weekday(.wide).month(.wide).day()))
            : (day, d.formatted(.dateTime.month(.wide).day()))
    }

    private var monthGrid: some View {
        let first = month
        let days = cal.range(of: .day, in: .month, for: first)!.count
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let byDay = Dictionary(grouping: model.events, by: \.dayKey)
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let ordered = Array(symbols[(cal.firstWeekday - 1)...] + symbols[..<(cal.firstWeekday - 1)])
        return Card(level: .raised) {
            Text(first.formatted(.dateTime.month(.wide).year())).type(.title).optical(.title).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, Space.half)
                .overlay(alignment: .trailing) { // full-size buttons that don't push the title down
                    HStack(spacing: 0) {
                        Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle()) }.accessibilityLabel("Previous month")
                        Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle()) }.accessibilityLabel("Next month")
                    }
                    .padding(.trailing, -Space.tight)
                }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 8) {
                // The three loops share one grid, so their ids must not overlap (equal ids hid days 1–6)
                ForEach(0..<7, id: \.self) { i in Text(ordered[i]).type(.label, .semibold).foregroundStyle(.secondary) }
                ForEach((0..<lead).map { "blank\($0)" }, id: \.self) { _ in Color.clear.frame(height: 40) }
                ForEach((1...days).map { "day\($0)" }, id: \.self) { key in
                    let d = Int(key.dropFirst(3))!
                    let date = cal.date(byAdding: .day, value: d - 1, to: first)!
                    let iso = Day.iso(date)
                    let evs = byDay[iso] ?? []
                    let isSel = iso == selected, isToday = iso == Day.iso()
                    Button { selected = iso } label: {
                        VStack(spacing: 4) {
                            Text("\(d)").type(.body, isToday || isSel ? .bold : .regular).monospacedDigit()
                                .foregroundStyle(isSel ? .white : isToday ? Color.accentColor : .primary)
                            HStack(spacing: 2) {
                                ForEach(evs.prefix(3)) { e in Circle().fill(isSel ? .white : kindColor(e)).frame(width: 4, height: 4) }
                            }
                            .frame(height: 4)
                        }
                        .type(.heading).frame(maxWidth: .infinity).frame(height: 40)
                        .background(isSel ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func shift(_ n: Int) {
        withAnimation(.snappy) { month = cal.date(byAdding: .month, value: n, to: month)! }
    }
}

func kindColor(_ e: CalEvent) -> Color {
    if e.isCompetition { return .red }
    if e.isHangar { return .orange }
    switch e.track {
    case "board": return .cyan
    case "build": return .teal
    case "ops": return .purple
    default: return .blue
    }
}

// MARK: - Signups

struct SignupsPage: View {
    @Environment(AppModel.self) private var model
    @Binding var open: CalEvent?
    @State private var weeks = 4

    var body: some View {
        let shifts = model.upcomingShifts(weeks: weeks)
            LazyVStack(alignment: .leading, spacing: 8) {
                Text(model.signsUpInApp ? "Parents and mentors sign up on the volunteer sheet. Tap a meeting to open it, and see if it has enough adults."
                                        : "Students sign up in Slack: react to the week's post in #meeting-signups. It shows up here right away.")
                    .type(.note).foregroundStyle(.secondary).optical(.note).padding(.bottom, Space.s1)
                if !model.loaded.contains("calendar") || !model.loaded.contains("signups") { SkeletonRows(count: 5) }
                ForEach(shifts) { sh in
                    Button { if let e = sh.event { open = e } } label: { SignupRow(shift: sh) }.buttonStyle(.plain)
                }
                if model.loaded.contains("calendar") {
                    Button("Show more") { weeks += 4 }.frame(maxWidth: .infinity).padding(.top, 8)
                }
            }
    }
}

struct SignupRow: View {
    @Environment(AppModel.self) private var model
    let shift: Shift
    var body: some View {
        let list = model.signups(for: shift.id)
        let cover = model.coverage(shift, list)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(shift.title).type(.body, .medium).strikethrough(shift.cancelled)
                    Text("\(Day.pretty(shift.date)) · \(shift.event?.whenLabel ?? "")").type(.detail).foregroundStyle(.secondary)
                }
                Spacer()
                if shift.cancelled { Pill(text: "Cancelled", tint: .red) }
                else if model.amGoing(shift.id) { Pill(text: "Going", systemImage: "checkmark", tint: .green) }
            }
            HStack(spacing: 8) {
                if list.isEmpty { Text("No one yet").type(.label).foregroundStyle(.secondary) }
                else {
                    AvatarStack(ids: list.prefix(6).map(\.uid), size: 20)
                    Text("\(list.count) going").type(.label).foregroundStyle(.secondary)
                }
                Spacer()
                if !shift.cancelled && !cover.ok { Pill(text: cover.label, tint: .orange) }
            }
        }
        .padding(Space.s2)
        .glass(16)
        .contentShape(Rectangle())
    }
}

// MARK: - Attendance

struct AttendancePage: View {
    @Environment(AppModel.self) private var model
    @State private var checkingIn = false

    var body: some View {
        let s = model.myScore
        let marks = model.mySeasonMarks
        Group {
                Card(level: .raised, spacing: Space.s2) {
                    Text("Your score · \(model.currentSeason.name)").type(.eyebrow).foregroundStyle(.secondary).optical(.eyebrow)
                    Text(s.score.formatted(.number.precision(.fractionLength(0...2)))).type(.figure).optical(.figure)
                    HStack(spacing: 8) {
                        Pill(text: "\(s.present) present", tint: .green)
                        if s.partial > 0 { Pill(text: "\(s.partial) partial", tint: .yellow) }
                        if s.excused > 0 { Pill(text: "\(s.excused) excused", tint: .blue) }
                        if s.unexcused > 0 { Pill(text: "\(s.unexcused) unexcused", tint: .red) }
                    }
                    Text("Present counts 1, Partial ½, online shifts a third, like the team's sheet.")
                        .type(.note).foregroundStyle(.secondary).optical(.note)
                    if Look.isMetal {
                        Button { checkingIn = true } label: {
                            Label("Check in", systemImage: "qrcode.viewfinder").type(.heading)
                                .frame(maxWidth: .infinity).frame(height: 48).liquidMetal()
                        }
                        .buttonStyle(MetalPressStyle())
                    } else {
                        Button { checkingIn = true } label: {
                            Label("Check in", systemImage: "qrcode.viewfinder").type(.heading).frame(maxWidth: .infinity).frame(height: 40)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.roundedRectangle(radius: 12))
                    }
                }
                if model.isLead {
                    Card(spacing: Space.s2) {
                        Text("For leads").type(.heading).optical(.heading)
                        NavigationLink { TakeAttendanceView() } label: {
                            Label("Take attendance, students grid and roster", systemImage: "checklist")
                        }
                        NavigationLink(value: YouPage.analytics) {
                            Label("Analytics", systemImage: "chart.bar.xaxis")
                        }
                    }
                }
            PageSection("Your meetings") {
                if !model.loaded.contains("attendance") { SkeletonRows(count: 3) }
                else if marks.isEmpty { EmptyNote(systemImage: "checkmark.seal", title: "No marks yet this season", detail: "Each meeting you check in to shows up here.") }
                ForEach(marks) { m in
                    let st = MarkStatus(rawValue: m.status)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.title.isEmpty ? "Meeting" : m.title).type(.body, .medium)
                            Text(Day.date(m.date)?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? m.date).type(.detail).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let st { Pill(text: st.label, tint: st.tint) }
                    }
                    .padding(Space.s2)
                    .glass(16)
                }
            }
        }
        .sheet(isPresented: $checkingIn) { CheckInSheet() }
    }
}

// MARK: - Agendas

/// Hangar agendas, plus the Board, Build Committee and Operations agendas (also on Action Items), like the website's
/// Meetings › Agendas tabs.
struct AgendasPage: View {
    @Environment(AppModel.self) private var model
    @State private var kind: Track?
    var body: some View {
        VStack(spacing: Space.s2) {
            Picker("Which meeting", selection: $kind) {
                Text("Hangar").tag(Track?.none)
                ForEach(Track.allCases.filter { $0 != .board || model.canSeeBoardRoom }) { Text($0 == .build ? "Build Com." : $0 == .ops ? "Ops" : $0.label).tag(Track?.some($0)) }
            }
            .pickerStyle(.segmented)
            if let kind { AgendaDocsList(track: kind, scrolls: false) } else { hangar }
        }
    }

    private var hangar: some View {
        let list = model.seasonAgendas
        return LazyVStack(alignment: .leading, spacing: 8) {
                Text("What's planned for each hangar meeting. Agendas are written in Slack (#meeting-agendas) and copied here.")
                    .type(.note).foregroundStyle(.secondary).optical(.note).padding(.bottom, Space.s1)
                if !model.loaded.contains("agendas") && !model.demo { SkeletonRows(count: 4) }
                else if list.isEmpty { EmptyNote(systemImage: "doc.text", title: "No agendas yet this season") }
                ForEach(list) { a in
                    NavigationLink(value: a) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(a.title).type(.body, .medium).foregroundStyle(.primary)
                            FlowLayout(spacing: 8, lineSpacing: 2) {
                                Text(Day.pretty(a.date))
                                ForEach(a.subteamIds.compactMap { model.subteam($0) }) { s in
                                    HStack(spacing: 4) { SubteamDot(color: s.color, size: 7); Text(s.name) }
                                }
                                if !a.authorName.isEmpty { Text("· \(a.authorName)") }
                            }
                            .type(.label).foregroundStyle(.secondary)
                            Text(AgendaText.plain(a.body)).type(.detail).foregroundStyle(.secondary).lineLimit(3)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Space.s2)
                        .glass(16)
                    }
                    .buttonStyle(.plain)
                }
            }
        .onAppear { model.wantAgendas() }
    }
}

/// Slack's formatting made readable: <url|label> links, *bold*, &amp; and friends.
enum AgendaText {
    static func plain(_ s: String) -> String {
        var t = s.replacingOccurrences(of: #"<(https?://[^|>\s]+)\|([^>]*)>"#, with: "$2", options: .regularExpression)
        t = t.replacingOccurrences(of: #"<(https?://[^>\s]+)>"#, with: "$1", options: .regularExpression)
        return t.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&amp;", with: "&")
    }
    static func attributed(_ s: String) -> AttributedString {
        var md = s.replacingOccurrences(of: #"<(https?://[^|>\s]+)\|([^>]*)>"#, with: "[$2]($1)", options: .regularExpression)
        md = md.replacingOccurrences(of: #"<(https?://[^>\s]+)>"#, with: "[$1]($1)", options: .regularExpression)
        md = md.replacingOccurrences(of: #"(^|[\s(])\*([^*\n]+)\*"#, with: "$1**$2**", options: .regularExpression)
        md = md.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&amp;", with: "&")
        return (try? AttributedString(markdown: md, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(plain(s))
    }
}

struct AgendaDetailView: View {
    @Environment(AppModel.self) private var model
    let agenda: Agenda
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(agenda.title).type(.title)
                    Text([Day.pretty(agenda.date), agenda.authorName].filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary)
                }
            }
            Section { Text(AgendaText.attributed(agenda.body)).textSelection(.enabled) }
            let tasks = agenda.taskIds.compactMap { model.task($0) }
            if !tasks.isEmpty {
                Section("Tasks") {
                    ForEach(tasks) { t in NavigationLink(value: t) { Text(t.title) } }
                }
            }
            if let url = URL(string: agenda.permalink), !agenda.permalink.isEmpty {
                Section { Link(destination: url) { Label("Open in Slack", systemImage: "number") } }
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Rows and the meeting sheet

/// The time and the place on one line, or on a line each when they don't both fit, so neither is cut short.
struct WhenWhere: View {
    let event: CalEvent
    var body: some View {
        let place = event.place.isEmpty ? event.service : event.shortPlace
        ViewThatFits(in: .horizontal) {
            Text([event.whenLabel, place].filter { !$0.isEmpty }.joined(separator: " · ")).lineLimit(1)
            VStack(alignment: .leading, spacing: 0) { Text(event.whenLabel); if !place.isEmpty { Text(place) } }
        }
        .type(.detail).foregroundStyle(.secondary)
    }
}

struct MeetingRow: View {
    @Environment(AppModel.self) private var model
    let event: CalEvent

    var body: some View {
        let cancelled = model.isCancelled(event)
        HStack(spacing: 16) {
            VStack(spacing: Space.s1) {
                Text(event.startDate.formatted(.dateTime.month(.abbreviated))).type(.eyebrow).foregroundStyle(kindColor(event)).optical(.eyebrow)
                Text(event.startDate.formatted(.dateTime.day())).type(.title).monospacedDigit().optical(.title)
            }
            .frame(width: 44, height: 48)
            .background(kindColor(event).opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                // The pill sits by the title, so the time and place keep the whole width
                HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
                    Text(event.title).type(.body, .medium).strikethrough(cancelled).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    if cancelled { Pill(text: "Cancelled", tint: .red) }
                    else if model.amGoing(event.id) { Pill(text: "Going", systemImage: "checkmark", tint: .green) }
                }
                WhenWhere(event: event)
            }
        }
        .padding(Space.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(16)
        .contentShape(Rectangle())
    }
}

struct MeetingDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let event: CalEvent
    @State private var addingPeople = false

    var body: some View {
        let sh = model.shift(event.id)
        let list = model.signups(for: event.id)
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(event.title).type(.title)
                        Text(event.allDay ? event.whenLabel : "\(event.startDate.formatted(.dateTime.weekday(.wide).month().day())) · \(event.whenLabel)")
                            .foregroundStyle(.secondary)
                        if model.isCancelled(event) {
                            Pill(text: "Cancelled\(cancelReason)", systemImage: "xmark", tint: .red).padding(.top, 4)
                        }
                    }
                    .padding(.vertical, 4)
                }
                if !event.place.isEmpty {
                    Section("Where") {
                        Button {
                            openURL(URL(string: "maps://?q=\(event.place.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")")!)
                        } label: {
                            Label { Text(event.place).foregroundStyle(.primary) } icon: { Image(systemName: "mappin.and.ellipse") }
                        }
                    }
                }
                if let url = URL(string: event.link), !event.link.isEmpty {
                    Section("Online") {
                        Link(destination: url) { Label("Join on \(event.service)", systemImage: "video.fill") }
                        if !event.code.isEmpty { Text(event.code).foregroundStyle(.secondary).textSelection(.enabled) }
                    }
                }
                Section {
                    signupAction(sh)
                    if let sh, !sh.cancelled {
                        let c = model.coverage(sh, list)
                        if !c.ok { Label(c.label, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                    }
                } header: { Text("Signing up") }
                if !list.isEmpty {
                    people("Adults", list.filter(\.isAdult))
                    people("Leadership", list.filter { !$0.isAdult && $0.leader })
                    people("Students", list.filter { !$0.isAdult && !$0.leader })
                }
                agendaSection
                if !event.description.isEmpty {
                    Section("Details") { Text(event.description).textSelection(.enabled) }
                }
            }
            .scrollContentBackground(.hidden)
            .appBackground()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear { model.wantMeetingAgendas(event) }
            .navigationDestination(for: WebLink.self) { WebPageView(title: $0.title, path: $0.path) }
            .navigationDestination(for: Agenda.self) { AgendaDetailView(agenda: $0) }
            .navigationDestination(for: AgendaDoc.self) { AgendaDocView(doc: $0) }
            .navigationDestination(for: TaskItem.self) { TaskDetailView(taskId: $0.id) }
            .sheet(isPresented: $addingPeople) { if let sh { AddPeopleView(shift: sh) } }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func people(_ title: String, _ rows: [Signup]) -> some View {
        if !rows.isEmpty {
            Section("\(title) · \(rows.count)") {
                ForEach(rows) { s in
                    HStack(spacing: 8) {
                        PersonAvatar(id: s.uid, size: 28)
                        Text(model.person(s.uid)?.name ?? s.name)
                        if s.femaleAdult { Text("F").type(.label, .bold).foregroundStyle(.secondary) }
                    }
                    .swipeActions {
                        if model.isLead { Button("Remove", role: .destructive) { model.removeSignup(s) } }
                    }
                }
            }
        }
    }

    /// The meeting's agenda, under who's coming: what was posted in Slack for the day, and for a Board, Build
    /// Committee or Operations meeting its agenda document or Google Doc. Nothing when there isn't one yet.
    @ViewBuilder private var agendaSection: some View {
        let a = model.agendas(for: event)
        if !a.slack.isEmpty || !a.docs.isEmpty || !a.google.isEmpty {
            Section("Agenda") {
                ForEach(a.slack) { ag in
                    NavigationLink(value: ag) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ag.title).type(.body, .medium)
                            if !ag.authorName.isEmpty { Text(ag.authorName).type(.label).foregroundStyle(.secondary) }
                            Text(AgendaText.plain(ag.body)).type(.detail).foregroundStyle(.secondary).lineLimit(4)
                        }
                        .padding(.vertical, 2)
                    }
                }
                ForEach(a.docs) { d in
                    NavigationLink(value: d) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(Track(rawValue: d.track)?.label ?? "Meeting") agenda").type(.body, .medium)
                            Text(d.items.isEmpty ? "No topics yet" : "\(d.items.count) topic\(d.items.count == 1 ? "" : "s")\(d.totalMinutes > 0 ? " · \(d.totalMinutes) min" : "")")
                                .type(.label).foregroundStyle(.secondary)
                            ForEach(Array(d.items.prefix(5).enumerated()), id: \.offset) { _, it in
                                Text("• \(it.topic)\(it.who.isEmpty ? "" : " (\(it.who))")").type(.detail).foregroundStyle(.secondary).lineLimit(1)
                            }
                            if d.items.count > 5 { Text("+ \(d.items.count - 5) more").type(.label).foregroundStyle(.tertiary) }
                        }
                        .padding(.vertical, 2)
                    }
                }
                ForEach(a.google) { g in
                    if let url = URL(string: g.url) {
                        Link(destination: url) {
                            Label(g.title.isEmpty ? "Agenda (Google Doc)" : g.title, systemImage: "doc.richtext.fill")
                        }
                    }
                }
            }
        }
    }

    private var cancelReason: String {
        let r = model.meetingExtras[event.id]?.str("cancelReason") ?? ""
        return r.isEmpty ? "" : ": \(r)"
    }

    /// Students sign up in Slack, parents and mentors on the volunteer sheet; the bot copies both to the board.
    @ViewBuilder private func signupAction(_ sh: Shift?) -> some View {
        if sh?.cancelled == true {
            Text("This meeting is cancelled.").foregroundStyle(.secondary)
        } else if model.signsUpInApp {
            if model.amGoing(event.id) {
                Label("You're volunteering", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else if let url = model.signupSheetURL {
                Link(destination: url) { Label("Sign up on the sheet", systemImage: "hand.raised.fill") }
                Text("Opens the volunteer sheet. Write your name under this meeting's date; it shows here within 10 minutes.").type(.note).foregroundStyle(.secondary)
            } else {
                Text("Sign-up sheet not set yet").foregroundStyle(.secondary)
            }
        } else if model.amGoing(event.id) {
            Label("You're going", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        } else if let url = model.slackSignupURL(event.id) {
            Link(destination: url) { Label("Sign up on Slack", systemImage: "hand.raised.fill") }
            Text("Opens this meeting's post in #meeting-signups. React to sign up.").type(.note).foregroundStyle(.secondary)
        } else {
            Text("Not posted in Slack yet").foregroundStyle(.secondary)
        }
        if model.isLead, let sh, !sh.cancelled {
            Button { addingPeople = true } label: { Label("Add someone", systemImage: "person.badge.plus") }
        }
    }
}
