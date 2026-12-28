import SwiftUI

/// Timeline: the season's goals and the milestones to get there (a step, in the code), in date order down the page. The website's Timeline on a phone.
/// The top says what's on now, what's next and how long until the next competition; under it are the things to fix, each with a
/// button that fixes it. Tapping a goal or a milestone opens its card, like everywhere else.
/// Color always means the same thing: green done, blue on now, gray later, orange dates that don't fit, red overdue.
struct SeasonTimelineView: View {
    enum Sheet: Identifiable {
        case goal, step(String), date(SeasonPlan.Row), meeting(CalEvent)
        var id: String {
            switch self {
            case .goal: "goal"
            case .step(let g): "step-\(g)"
            case .date(let r): "date-\(r.id)"
            case .meeting(let e): "meeting-\(e.id)"
            }
        }
    }
    /// What just changed, and the way back.
    struct ChangeNote: Equatable {
        let id = UUID()
        let text: String, changes: [AppModel.TaskChange]
        static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    }
    @Environment(AppModel.self) private var model
    /// "all", "mine" or a subteam
    @State private var show = "all"
    @State private var allFixes = false
    @State private var sheet: Sheet?
    @State private var note: ChangeNote?

    var body: some View {
        let plan = model.seasonPlan
        let sections = plan.sections(ops: model.opsSubteams, show: show, me: model.uid)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !model.loaded.contains("tasks") && !model.demo { SkeletonRows(count: 4) }
                else if sections.isEmpty && show == "all" { empty }
                else {
                    PlanSummary(plan: plan, sections: sections, sheet: $sheet)
                    fixes(plan, plan.problems(sections))
                    showPicker(plan)
                    if sections.isEmpty {
                        Text(show == "mine" ? "Nothing on the timeline has your name on it." : "This subteam has nothing on the timeline.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(24).glass(18)
                    } else { PlanList(plan: plan, sections: sections, sheet: $sheet) }
                    webPlan
                }
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28)
        }
        .appBackground(Brand.violet)
        .navigationTitle("Timeline")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.canEdit { ToolbarItem(placement: .primaryAction) { Button("Add a goal", systemImage: "plus") { sheet = .goal } } }
        }
        .safeAreaInset(edge: .bottom) { if let note { undoBar(note) } }
        .task(id: note) {
            guard note != nil else { return }
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { note = nil }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .goal: GoalForm()
            case .step(let id): MilestoneForm(goalId: id)
            case .date(let r): NewDateForm(row: r, today: plan.today) { due in move(r, start: r.item.isGoal ? nil : min(r.start ?? due, due), due: due) }
            case .meeting(let e): MeetingDetailView(event: e)
            }
        }
        #if DEBUG
        // Test hook for the Simulator: -timeline goal | step:<goal id>
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            guard let i = args.firstIndex(of: "-timeline"), i + 1 < args.count, sheet == nil else { return }
            let p = args[i + 1].split(separator: ":").map(String.init)
            if p[0] == "goal" { sheet = .goal } else if p[0] == "step", p.count > 1 { sheet = .step(p[1]) }
        }
        #endif
    }

    // MARK: Things to fix: said in a sentence, with the button that fixes it

    @ViewBuilder private func fixes(_ plan: SeasonPlan, _ list: [SeasonPlan.Row]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("\(count(list.count, "thing")) to fix").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
                ForEach(allFixes ? list : Array(list.prefix(1))) { fix(plan, $0) } // one, so the plan itself is in sight
                if list.count > 1 {
                    Button(allFixes ? "Show fewer" : "Show all \(list.count)") { allFixes.toggle() }.font(.subheadline.weight(.semibold)).padding(.leading, 30)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(14).glass(18)
        }
    }

    private func fix(_ plan: SeasonPlan, _ r: SeasonPlan.Row) -> some View {
        let s = plan.status(r)
        let said = words(for: r, s, plan)
        return VStack(alignment: .leading, spacing: 10) {
            TaskLink(id: r.id) {
                HStack(alignment: .top, spacing: 10) {
                    KindIcon(kind: s.kind)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(said.what).font(.subheadline.weight(.semibold))
                        Text(said.why).font(.footnote).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
            }
            if model.canEdit {
                HStack(spacing: 8) {
                    if let c = s.clash {
                        Button("Move it to \(short(c.to))") { move(r, start: r.item.isGoal ? nil : c.to, due: r.item.isGoal ? c.to : c.to + (r.due ?? 0) - (r.start ?? 0)) }
                    } else {
                        Button("It's done") { note = ChangeNote(text: "\(quoted(r)) is done", changes: model.markDone(r.id)) }
                        Button("New date") { sheet = .date(r) }
                    }
                }
                .font(.subheadline.weight(.semibold)).buttonStyle(.bordered).buttonBorderShape(.capsule).tint(.primary).padding(.leading, 30)
            }
        }
    }

    private func words(for r: SeasonPlan.Row, _ s: SeasonPlan.Status, _ plan: SeasonPlan) -> (what: String, why: String) {
        let goal = r.item.isGoal, due = r.due ?? plan.today
        guard let c = s.clash, let dep = plan.rows[c.dep] else {
            let n = plan.waiting(on: r.id), who = model.names(r)
            return ("\(quoted(r)) was due \(short(due))",
                    dots(["\(SeasonPlan.days(plan.today - due)) ago", who.isEmpty ? model.nobody(r).lowercasedFirst : who, n > 0 ? "\(count(n, "milestone")) waiting for it" : ""]))
        }
        let depDue = short(dep.due ?? c.to)
        if goal {
            let comp = model.events.filter { $0.isCompetition && !$0.isNotCompeting && (SeasonPlan.day($0.dayKey) ?? 0) >= due }.min { $0.dayKey < $1.dayKey }
            var why = "It's due \(short(due)), but \(quoted(dep)) isn't due until \(depDue)."
            if let comp, let day = SeasonPlan.day(comp.dayKey), c.to >= day { why += " That's after \(comp.title) starts." }
            return ("\(quoted(r)) is due before its last milestone", why)
        }
        let verb = r.hasStart ? "starts" : "is due"
        return ("\(quoted(r)) \(verb) too early", "It \(verb) \(short(r.start ?? due)), but it has to wait for \(quoted(dep)), due \(depDue).")
    }

    private func move(_ r: SeasonPlan.Row, start: Int?, due: Int) {
        guard let (changes, later) = model.setDays(r.id, start: start, due: due) else { return }
        let when = start == nil || start == due ? "due \(short(due))" : span(start ?? due, due)
        note = ChangeNote(text: "\(quoted(r)) is now \(when)" + (later > 0 ? ", and \(count(later, "later milestone")) moved with it" : ""), changes: changes)
    }

    private func undoBar(_ n: ChangeNote) -> some View {
        HStack(spacing: 12) {
            Text(n.text).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            Button("Undo") { model.apply(n.changes, undo: true); note = nil }.fontWeight(.semibold)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Color.sheet, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        .padding(.horizontal, 16).padding(.bottom, 8)
    }

    // MARK: Whose milestones

    private func showPicker(_ plan: SeasonPlan) -> some View {
        let here = Set(plan.sections(ops: model.opsSubteams).flatMap { s in s.lines.map { $0.row.item.subteamId } + [s.goal?.item.subteamId ?? ""] })
        let boards = model.boards.filter { here.contains($0.id) || $0.id == show }
        let label = show == "all" ? "Everyone's milestones" : show == "mine" ? "My milestones" : model.subteam(show)?.name ?? ""
        return Menu {
            Picker("Whose milestones", selection: $show) {
                Text("Everyone's milestones").tag("all")
                Text("My milestones").tag("mine")
                ForEach(boards) { Text($0.name).tag($0.id) }
            }
        } label: {
            HStack {
                Text(label).font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary).padding(.horizontal, 14).padding(.vertical, 13).contentShape(Rectangle()).glass(14)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Whose milestones to show: \(label)")
    }

    // MARK: Nothing planned yet, and planning the whole season at once

    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: "flag").font(.largeTitle).foregroundStyle(.secondary)
            Text("No plan for \(model.currentSeason.name) yet").font(.headline)
            Text(model.canEdit ? "A plan is a few goals, each with the milestones to get there. Add the first goal." : "The team's goals show up here once they're added.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if model.canEdit { Button("Add a goal") { sheet = .goal }.buttonStyle(.borderedProminent).padding(.top, 4) }
            webPlan
        }
        .frame(maxWidth: .infinity).padding(28).glass(22)
    }

    /// The kickoff plan and pasting a whole plan are on the website, for leads and the Board.
    @ViewBuilder private var webPlan: some View {
        if !model.demo && (model.isLead || model.isBoardMember) {
            VStack(spacing: 6) {
                Text("The kickoff plan and Replace plan are at the bottom of the website's Timeline.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                NavigationLink(value: WebLink(title: "Timeline", path: "timeline")) { Text("Open the website's Timeline").fontWeight(.semibold) }
            }
            .font(.footnote).frame(maxWidth: .infinity).padding(.top, 4)
        }
    }
}

// MARK: - Words

private func short(_ day: Int) -> String { Day.date(SeasonPlan.iso(day))?.formatted(.dateTime.month(.abbreviated).day()) ?? "" }
private func span(_ a: Int, _ b: Int) -> String {
    if a == b { return short(b) }
    let to = SeasonPlan.iso(b)
    return "\(short(a)) – \(SeasonPlan.iso(a).prefix(7) == to.prefix(7) ? String(Int(to.suffix(2)) ?? 0) : short(b))"
}
private func count(_ n: Int, _ one: String) -> String { "\(n) \(one)\(n == 1 ? "" : "s")" }
private func dots(_ s: [String]) -> String { s.filter { !$0.isEmpty }.joined(separator: " · ") }
private func quoted(_ r: SeasonPlan.Row) -> String { "“\(r.item.title)”" }

private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

private extension AppModel {
    func nobody(_ r: SeasonPlan.Row) -> String { task(r.id).map { onPlan($0) } ?? true ? "No project manager yet" : "No one yet" }
    /// "Sam, You +1"
    func names(_ r: SeasonPlan.Row) -> String {
        let all = r.item.who.compactMap { $0 == uid ? "You" : person($0)?.firstName }
        return all.prefix(2).joined(separator: ", ") + (all.count > 2 ? " +\(all.count - 2)" : "")
    }
    func subteamName(_ r: SeasonPlan.Row) -> String { r.item.subteamId == "goals" ? "" : subteam(r.item.subteamId)?.name ?? "" }
}

private extension Color {
    /// What's on now: each look has its own blue.
    static var now: Color { Look.isMetal ? Look.accent : .accentColor }
}

private extension SeasonPlan.Kind {
    var color: Color {
        switch self {
        case .done: .green
        case .late: .red
        case .clash: Look.pair(0xB25000, 0xFF9F29) // dark enough to read on white
        case .doing, .ready: .now
        case .next: .secondary
        }
    }
}

private struct KindIcon: View {
    let kind: SeasonPlan.Kind
    var goal = false
    var body: some View {
        Image(systemName: name).foregroundStyle(kind.color).frame(width: 20).accessibilityHidden(true)
    }
    private var name: String {
        switch kind {
        case .done: "checkmark.circle.fill"
        case .late, .clash: "exclamationmark.circle.fill"
        case .doing: goal ? "flag" : "circle.lefthalf.filled"
        case .ready, .next: goal ? "flag" : "circle"
        }
    }
}

/// Opens a goal or step's own card.
private struct TaskLink<Label: View>: View {
    @Environment(AppModel.self) private var model
    let id: String
    @ViewBuilder let label: Label
    var body: some View {
        if let t = model.task(id) { NavigationLink(value: t) { label.contentShape(Rectangle()) }.buttonStyle(.plain) } else { label }
    }
}

// MARK: - The top: what's on now, what's next, and the next competition

private struct PlanSummary: View {
    @Environment(AppModel.self) private var model
    let plan: SeasonPlan, sections: [SeasonPlan.Section]
    @Binding var sheet: SeasonTimelineView.Sheet?

    var body: some View {
        let steps = sections.flatMap(\.lines).map(\.row).filter { !$0.item.isGoal }
        let done = "\(steps.filter(\.item.done).count) of \(count(steps.count, "milestone")) done"
        VStack(spacing: 0) {
            NowAndNext(plan: plan, sections: sections)
            Divider()
            if let c = model.nextCompetition {
                let n = (SeasonPlan.day(c.dayKey) ?? plan.today) - plan.today
                Button { sheet = .meeting(c) } label: {
                    PlanLine(label: "Competition", title: n <= 0 ? "Happening now" : SeasonPlan.days(n), sub: "\(c.title) · \(short(plan.today + n))", more: done)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else { PlanLine(label: "So far", title: done, sub: "No competition on the calendar yet") }
        }
        .glass(18)
    }
}

/// The milestone to work on now and the one after it. On the Timeline and on Home.
private struct NowAndNext: View {
    @Environment(AppModel.self) private var model
    let plan: SeasonPlan, sections: [SeasonPlan.Section]
    var labelWidth: CGFloat = 88

    var body: some View {
        let open = sections.flatMap(\.lines).map(\.row).filter { !$0.item.isGoal && !$0.item.done && !$0.undated }
        let going = open.filter { [.doing, .ready].contains(plan.status($0).kind) }
        let coming = open.filter { [.next, .clash].contains(plan.status($0).kind) && ($0.start ?? 0) > plan.today }
        let now = going.min { ($0.due ?? 0) < ($1.due ?? 0) }, more = going.count - 1
        let next = coming.min { ($0.start ?? 0) < ($1.start ?? 0) }
        if let now {
            TaskLink(id: now.id) { PlanLine(label: "Now", labelWidth: labelWidth, color: .now, title: now.item.title, sub: "due \(short(now.due ?? 0)) · \(who(now))", more: more > 0 ? "and \(more) more" : "") }
        } else { PlanLine(label: "Now", labelWidth: labelWidth, color: .now, sub: "Nothing has to be going right now.") }
        Divider()
        if let next {
            TaskLink(id: next.id) { PlanLine(label: "Next", labelWidth: labelWidth, title: next.item.title, sub: "\(next.hasStart ? "starts" : "due") \(short(next.start ?? 0)) · \(who(next))") }
        } else { PlanLine(label: "Next", labelWidth: labelWidth, sub: "Nothing else is planned.") }
    }

    private func who(_ r: SeasonPlan.Row) -> String { let w = model.names(r); return w.isEmpty ? model.nobody(r).lowercasedFirst : w }
}

private struct PlanLine: View {
    let label: String
    var labelWidth: CGFloat = 88 // fits "Competition"
    var color: Color = .secondary
    var title = ""
    let sub: String
    var more = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label).font(.footnote.weight(.semibold)).foregroundStyle(color).frame(width: labelWidth, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                if !title.isEmpty { Text(title).font(.subheadline.weight(.semibold)) }
                Text(sub).font(.footnote).foregroundStyle(.secondary)
                if !more.isEmpty { Text(more).font(.footnote).foregroundStyle(.secondary) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
    }
}

/// A piece for each step, colored by how it's doing.
private struct StepBar: View {
    let plan: SeasonPlan, steps: [SeasonPlan.Row]
    var body: some View {
        HStack(spacing: 3) {
            ForEach(steps) { s in
                let k = plan.status(s).kind
                Capsule().fill(k == .next ? Color.secondary.opacity(0.3) : k.color)
            }
        }
        .frame(height: 5).accessibilityHidden(true)
    }
}

// MARK: - On Home: the next goal, what's on now, what's next, and whether something has to be fixed

struct HomeTimeline: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let plan = model.seasonPlan
        let sections = plan.sections(ops: model.opsSubteams)
        let loading = !model.loaded.contains("tasks")
        if loading || !sections.isEmpty || model.canEdit {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionTitle(text: "Timeline")
                    NavigationLink("See all", value: TasksPage.timeline).font(.subheadline.weight(.medium)).accessibilityLabel("See the whole Timeline")
                }
                if loading { SkeletonRows(count: 2) }
                else if sections.isEmpty { noPlan }
                else { card(plan, sections) }
            }
        }
    }

    private func card(_ plan: SeasonPlan, _ sections: [SeasonPlan.Section]) -> some View {
        let goal = sections.compactMap(\.goal).first { !$0.item.done && $0.due != nil }
        let problems = plan.problems(sections)
        return VStack(spacing: 0) {
            if let goal { goalRow(plan, goal); Divider() }
            NowAndNext(plan: plan, sections: sections, labelWidth: 44)
            if let worst = problems.first {
                Divider()
                NavigationLink(value: TasksPage.timeline) {
                    HStack(spacing: 10) {
                        KindIcon(kind: plan.status(worst).kind)
                        Text("\(count(problems.count, "thing")) to fix").font(.subheadline.weight(.semibold))
                        Spacer(minLength: 0)
                        chevron
                    }
                    .padding(.horizontal, 14).frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .glass(22, tint: Brand.violet)
    }

    private func goalRow(_ plan: SeasonPlan, _ g: SeasonPlan.Row) -> some View {
        let n = (g.due ?? plan.today) - plan.today, steps = plan.steps(of: g.id)
        let away = n < 0 ? "\(SeasonPlan.days(-n)) overdue" : SeasonPlan.away(n)
        return NavigationLink(value: TasksPage.timeline) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Next goal · \(away)").font(.caption.weight(.bold)).foregroundStyle(n < 0 ? SeasonPlan.Kind.late.color : Brand.violet).textCase(.uppercase).tracking(0.5)
                HStack(spacing: 10) {
                    Text(g.item.title).font(.headline).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    chevron
                }
                Text(dots(["Due \(short(plan.today + n))", steps.isEmpty ? "no milestones yet" : "\(steps.filter(\.item.done).count) of \(count(steps.count, "milestone")) done"]))
                    .font(.subheadline).foregroundStyle(.secondary)
                if !steps.isEmpty { StepBar(plan: plan, steps: steps).padding(.top, 4) }
            }
            .padding(14).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var noPlan: some View {
        NavigationLink(value: TasksPage.timeline) {
            HStack(spacing: 12) {
                IconTile(systemImage: "flag.fill", color: Brand.violet, size: 36)
                Text("No plan for \(model.currentSeason.name) yet. Add the first goal.").foregroundStyle(.secondary).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                chevron
            }
            .padding(14).contentShape(Rectangle()).glass(18)
        }
        .buttonStyle(.plain)
    }

    private var chevron: some View { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true) }
}

// MARK: - The plan: a line down the page, from what's overdue to the last goal

private struct PlanList: View {
    @Environment(AppModel.self) private var model
    let plan: SeasonPlan, sections: [SeasonPlan.Section]
    @Binding var sheet: SeasonTimelineView.Sheet?
    /// Folded: finished goals and undated tasks start that way. What each person flips is remembered.
    @AppStorage("timelineFlipped") private var flipped = ""

    private enum Stop: Identifiable {
        case today, goal(SeasonPlan.Section, SeasonPlan.Row), comp(CalEvent, Int)
        var id: String {
            switch self {
            case .today: "today"
            case .goal(let s, _): "goal-\(s.id)"
            case .comp(let c, _): "comp-\(c.id)"
            }
        }
    }

    private var stops: [Stop] {
        var out: [Stop] = [], todayUp = false
        var comps = model.upcoming.filter { $0.isCompetition && !$0.isNotCompeting }.compactMap { c in SeasonPlan.day(c.dayKey).map { (c, $0) } }
        func upTo(_ due: Int) {
            if !todayUp && due >= plan.today { todayUp = true; out.append(.today) }
            while let c = comps.first, c.1 <= due { out.append(.comp(c.0, c.1)); comps.removeFirst() }
        }
        for s in sections { if let g = s.goal, let due = g.due { upTo(due); out.append(.goal(s, g)) } }
        upTo(out.contains { if case .goal = $0 { true } else { false } } ? .max : plan.today)
        return out
    }

    var body: some View {
        let line = stops
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                ForEach(line) { s in stop(s, first: s.id == line.first?.id, last: s.id == line.last?.id) }
            }
            ForEach(sections.filter { $0.goal?.due == nil }) { s in card(s) }
        }
    }

    @ViewBuilder private func stop(_ s: Stop, first: Bool, last: Bool) -> some View {
        switch s {
        case .today:
            StopRow(first: first, last: last, dot: .now, filled: true, day: "Today", away: short(plan.today), dayColor: .now) { EmptyView() }
        case .comp(let c, let day):
            StopRow(first: first, last: last, dot: .primary, filled: true, day: short(day), away: day <= plan.today ? "now" : SeasonPlan.away(day - plan.today)) {
                Button { sheet = .meeting(c) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "trophy").foregroundStyle(.secondary)
                        Text(c.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 13).contentShape(Rectangle()).glass(16)
                }
                .buttonStyle(.plain)
            }
        case .goal(let sec, let g):
            let kind = plan.status(g).kind, n = (g.due ?? plan.today) - plan.today
            StopRow(first: first, last: last, dot: kind.color, filled: kind != .next, day: short(plan.today + n),
                    away: g.item.done ? "done" : n < 0 ? "\(SeasonPlan.days(-n)) overdue" : SeasonPlan.away(n)) { card(sec) }
        }
    }

    private func card(_ s: SeasonPlan.Section) -> some View {
        let flips = Set(flipped.split(separator: ",").map(String.init))
        let folded = (s.id == "undated" || s.goal?.item.done == true) != flips.contains(s.id)
        return SectionCard(plan: plan, section: s, folded: folded, sheet: $sheet) { flipped = flips.symmetricDifference([s.id]).sorted().joined(separator: ",") }
    }
}

/// One date on the line: its dot, the day, and what's due then.
private struct StopRow<Content: View>: View {
    let first: Bool, last: Bool, dot: Color, filled: Bool, day: String, away: String
    var dayColor: Color = .primary
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(day).font(.subheadline.weight(.semibold)).foregroundStyle(dayColor)
                Text(away).font(.footnote).foregroundStyle(.secondary)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 24).padding(.bottom, last ? 0 : 18)
        .background(alignment: .topLeading) {
            VStack(spacing: 3) {
                Rectangle().fill(first ? .clear : Color.secondary.opacity(0.35)).frame(width: 2, height: 2)
                Circle().fill(filled ? dot : .clear).overlay(Circle().strokeBorder(dot, lineWidth: 2)).frame(width: 12, height: 12)
                Rectangle().fill(last ? .clear : Color.secondary.opacity(0.35)).frame(width: 2).frame(maxHeight: .infinity)
            }
            .accessibilityHidden(true)
        }
    }
}

/// A goal with its milestones, or the tasks that aren't part of one.
private struct SectionCard: View {
    @Environment(AppModel.self) private var model
    let plan: SeasonPlan, section: SeasonPlan.Section, folded: Bool
    @Binding var sheet: SeasonTimelineView.Sheet?
    let onFold: () -> Void

    var body: some View {
        let steps = section.goal.map { plan.steps(of: $0.id) } ?? []
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                if let g = section.goal { TaskLink(id: g.id) { title(steps) } } else { Button(action: onFold) { title(steps).contentShape(Rectangle()) }.buttonStyle(.plain) }
                if !section.lines.isEmpty {
                    Button(action: onFold) {
                        Image(systemName: folded ? "chevron.right" : "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).frame(width: 48, height: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("\(folded ? "Show" : "Hide") the milestones of \(section.title)")
                }
            }
            if !steps.isEmpty { StepBar(plan: plan, steps: steps).padding(.horizontal, 14).padding(.bottom, 10) }
            if let g = section.goal, plan.status(g).kind == .clash {
                Text(plan.status(g).text).font(.caption.weight(.semibold)).foregroundStyle(SeasonPlan.Kind.clash.color).padding(.horizontal, 14).padding(.bottom, 8)
            }
            if !folded {
                ForEach(section.lines) { StepRow(plan: plan, row: $0.row, depth: $0.depth) }
                if let g = section.goal, !g.item.done, model.canEdit {
                    Button { sheet = .step(g.id) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus").frame(width: 20)
                            Text(section.lines.isEmpty ? "Add its first milestone" : "Add a milestone")
                            Spacer(minLength: 0)
                        }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 14).frame(minHeight: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).glass(18)
    }

    private func title(_ steps: [SeasonPlan.Row]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(section.title).font(.headline).foregroundStyle(section.goal?.item.done == true ? .secondary : .primary)
            Text(meta(steps)).font(.footnote).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 14).padding(.top, 12).padding(.bottom, 10).padding(.trailing, 4)
    }

    private func meta(_ steps: [SeasonPlan.Row]) -> String {
        guard let g = section.goal else { return section.id == "undated" ? "Give these a due date to put them on the timeline" : count(section.lines.count, "task") }
        let sub = model.subteamName(g)
        let toFix = folded ? section.lines.filter { [.late, .clash].contains(plan.status($0.row).kind) }.count : 0
        return dots([sub.isEmpty ? "" : "\(sub) goal", steps.isEmpty ? "No milestones yet" : "\(steps.filter(\.item.done).count) of \(count(steps.count, "milestone")) done", model.names(g), toFix > 0 ? "\(toFix) to fix" : ""])
    }
}

private struct StepRow: View {
    @Environment(AppModel.self) private var model
    let plan: SeasonPlan, row: SeasonPlan.Row, depth: Int
    /// On a board its circle ticks it off, like a task's.
    var ticks = false

    var body: some View {
        let s = plan.status(row)
        TaskLink(id: row.id) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if ticks, model.canEdit, let t = model.task(row.id) {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.snappy) { model.move(t, to: row.item.done ? "todo" : model.doneColumnId) }
                    } label: { KindIcon(kind: s.kind, goal: row.item.isGoal).font(.title3).frame(width: 28, height: 28).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel(row.item.done ? "Mark not done" : "Mark done")
                } else { KindIcon(kind: s.kind, goal: row.item.isGoal) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.item.title).font(.subheadline.weight(.semibold)).foregroundStyle(row.item.done ? .secondary : .primary)
                    if !info.isEmpty { Text(info).font(.footnote).foregroundStyle(.secondary) }
                    if let id = s.waitsFor, let dep = plan.rows[id] { Text("Waiting for \(quoted(dep))").font(.footnote).foregroundStyle(.secondary) }
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 2) {
                    if let due = row.due { Text(row.item.isGoal || !row.hasStart ? short(due) : span(row.start ?? due, due)).font(.footnote) }
                    if !s.text.isEmpty { Text(s.text).font(.caption.weight(.semibold)).foregroundStyle(s.kind == .done ? .secondary : s.kind.color) }
                }
                .fixedSize()
            }
            .padding(.leading, 14 + CGFloat(depth) * 22).padding(.trailing, 14).padding(.vertical, 8).frame(minHeight: 48)
        }
    }

    private var info: String {
        let sub = model.subteamName(row), who = model.names(row)
        if row.item.isGoal {
            let inner = plan.steps(of: row.id)
            return dots([sub.isEmpty ? "Goal" : "\(sub) goal", inner.isEmpty ? "" : "\(inner.filter(\.item.done).count) of \(inner.count) done"])
        }
        return dots([who.isEmpty && !row.item.done ? model.nobody(row) : who, sub])
    }
}

// MARK: - On a board: its milestones, by the goal they're for

/// The Milestones tab of a board, or of My Work: what the Timeline asks of it, apart from the everyday tasks.
struct BoardMilestones: View {
    @Environment(AppModel.self) private var model
    let boardId: String
    var onlyMine = false
    @State private var adding: Adding?
    private struct Adding: Identifiable { let id: String }

    var body: some View {
        let plan = model.seasonPlan
        let sections = model.boardMilestones(boardId, onlyMine: onlyMine, plan)
        LazyVStack(alignment: .leading, spacing: 14) {
            if let c = model.nextCompetition, let day = SeasonPlan.day(c.dayKey) {
                Label("\(c.title) \(day <= plan.today ? "is on now" : "is \(SeasonPlan.away(day - plan.today))")", systemImage: "trophy.fill")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
            if sections.isEmpty { empty }
            ForEach(sections) { s in card(plan, s) }
        }
        .sheet(item: $adding) { MilestoneForm(goalId: $0.id, boardId: boardId) }
    }

    private func card(_ plan: SeasonPlan, _ s: SeasonPlan.Section) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let g = s.goal {
                TaskLink(id: g.id) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(g.item.subteamId == "goals" ? "Team goal" : "Goal").font(.caption.weight(.bold)).foregroundStyle(.indigo).textCase(.uppercase)
                            Text(s.title).font(.headline).foregroundStyle(g.item.done ? .secondary : .primary)
                            Text(meta(plan, g))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    .padding(14)
                }
            } else {
                Text(s.title).font(.headline).padding(14)
            }
            ForEach(s.lines) { StepRow(plan: plan, row: $0.row, depth: $0.depth, ticks: true) }
            if let g = s.goal, !g.item.done, boardId != "mine", model.canEdit {
                Button { adding = Adding(id: g.id) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus").frame(width: 20)
                        Text("Add a milestone")
                        Spacer(minLength: 0)
                    }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 14).frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).glass(18)
    }

    private func meta(_ plan: SeasonPlan, _ g: SeasonPlan.Row) -> String {
        guard let due = g.due else { return model.names(g) }
        return dots(["Due \(short(due))", g.item.done ? "done" : SeasonPlan.away(due - plan.today), model.names(g)])
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "flag").font(.largeTitle).foregroundStyle(.secondary)
            Text(onlyMine ? "None of these have you as project manager" : "No milestones yet").font(.headline).multilineTextAlignment(.center)
            Text("Milestones come from the Timeline: what this board has to reach for each of the team's goals, and who's managing it.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(28).glass(18)
    }
}

/// The + on a board's Milestones: for the next open goal, unless there's no goal yet to add it to.
struct NewMilestoneView: View {
    @Environment(AppModel.self) private var model
    let boardId: String
    var body: some View {
        if let g = MilestoneForm.openGoals(model.seasonPlan).first { MilestoneForm(goalId: g.id, boardId: boardId) } else { GoalForm(board: boardId) }
    }
}

// MARK: - A new date for something overdue

private struct NewDateForm: View {
    @Environment(\.dismiss) private var dismiss
    let row: SeasonPlan.Row, today: Int, onPick: (Int) -> Void
    @State private var due = Date().addingTimeInterval(3 * 86400)

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("New due date", selection: $due, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date).datePickerStyle(.graphical)
                } header: { Text("When will \(quoted(row)) be done?").textCase(nil) }
            }
            .planForm("New date", saving: false, ready: true, action: "Save") {
                if let d = SeasonPlan.day(Day.iso(due)) { onPick(max(d, today)) }
                dismiss()
            }
        }
    }
}

// MARK: - Adding

private struct GoalForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var due = Date().addingTimeInterval(21 * 86400)
    @State var board = "goals"
    @State private var who: [String] = []
    @State private var pickingPeople = false
    @State private var saving = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Robot designed", text: $title, axis: .vertical).font(.title3).focused($focused) }
                    footer: { Text("Something big the team has to reach. Add the milestones to get there next.") }
                Section {
                    DatePicker("Due", selection: $due, displayedComponents: .date)
                    Picker("Whose goal", selection: $board) {
                        Text("The whole team").tag("goals")
                        ForEach(model.boards) { Text($0.name).tag($0.id) }
                    }
                    ManagerRow(who: who) { pickingPeople = true }
                } footer: { if let c = model.nextCompetition { Text("\(c.title) is \(Day.pretty(c.dayKey)).") } }
            }
            .planForm("Add a goal", saving: saving, ready: !title.trimmingCharacters(in: .whitespaces).isEmpty) {
                saving = true
                Task {
                    do { try await model.addGoal(title: title.trimmingCharacters(in: .whitespacesAndNewlines), due: Day.iso(due), subteamId: board, who: who); dismiss() }
                    catch { model.toast = AppModel.friendly(error); saving = false }
                }
            }
            .sheet(isPresented: $pickingPeople) { PeoplePicker(title: "Project manager", selected: who) { who = $0 } }
            .onAppear { if let c = model.nextCompetition, let d = Day.date(c.dayKey) { due = d }; focused = true }
        }
    }
}

private struct ManagerRow: View {
    @Environment(AppModel.self) private var model
    let who: [String], pick: () -> Void
    var body: some View {
        Button(action: pick) {
            LabeledContent("Project manager", value: who.isEmpty ? "Decide later" : who.compactMap { model.person($0)?.firstName }.joined(separator: ", ")).foregroundStyle(.primary)
        }
    }
}

/// A milestone starts out right after the goal's last one, waiting on it: usually only the name needs typing.
struct MilestoneForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var goalId: String
    /// The board it's added from; empty on the Timeline.
    var boardId = ""
    @State private var title = ""
    @State private var dod = ""
    @State private var board = ""
    @State private var start = Date()
    @State private var due = Date()
    @State private var waits = ""
    @State private var who: [String] = []
    @State private var pickingPeople = false
    @State private var saving = false
    @FocusState private var focused: Bool

    /// The goals something can still be added to, the next one due first.
    static func openGoals(_ plan: SeasonPlan) -> [SeasonPlan.Row] {
        plan.order.compactMap { plan.rows[$0] }.filter { $0.item.isGoal && !$0.item.done }.sorted { ($0.due ?? .max, $0.item.position) < ($1.due ?? .max, $1.item.position) }
    }

    var body: some View {
        let plan = model.seasonPlan
        let steps = plan.steps(of: goalId).filter { !$0.item.done }
        NavigationStack {
            Form {
                Section { TextField("Drivetrain drives", text: $title, axis: .vertical).font(.title3).focused($focused) }
                    footer: { if let g = plan.rows[goalId] { Text("For “\(g.item.title)”\(g.due.map { ", due \(short($0))" } ?? "").") } }
                Section {
                    Picker("Goal", selection: $goalId) { ForEach(Self.openGoals(plan)) { Text($0.item.title).tag($0.id) } }
                    Picker("Subteam", selection: $board) { ForEach(model.boards) { Text($0.name).tag($0.id) } }
                    DatePicker("Starts", selection: $start, displayedComponents: .date)
                    DatePicker("Due", selection: $due, in: start..., displayedComponents: .date)
                    Picker("Can't start until", selection: $waits) {
                        Text("Any time").tag("")
                        ForEach(steps) { Text("\($0.item.title) is done").tag($0.item.id) }
                    }
                    ManagerRow(who: who) { pickingPeople = true }
                }
                Section { TextField("Like: drives a full match without a fault", text: $dod, axis: .vertical) } header: { Text("Done when") }
                    footer: { Text("It goes in the Milestones section of the subteam's board.") }
            }
            .planForm("Add a milestone", saving: saving, ready: !title.trimmingCharacters(in: .whitespaces).isEmpty && !board.isEmpty) {
                saving = true
                Task {
                    do {
                        try await model.addMilestone(to: goalId, title: title.trimmingCharacters(in: .whitespacesAndNewlines), subteamId: board,
                                                start: Day.iso(min(start, due)), due: Day.iso(due), waitsOn: waits, who: who, dod: dod.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    } catch { model.toast = AppModel.friendly(error); saving = false }
                }
            }
            .sheet(isPresented: $pickingPeople) { PeoplePicker(title: "Project manager", selected: who) { who = $0 } }
            .onChange(of: goalId) { fill(model.seasonPlan) }
            .onAppear { if board.isEmpty { fill(plan) }; focused = true }
        }
    }

    private func fill(_ plan: SeasonPlan) {
        guard let g = plan.rows[goalId] else { return }
        let last = plan.steps(of: goalId).filter { $0.due != nil }.max { ($0.due!, $0.item.id) < ($1.due!, $1.item.id) }
        var s = max(plan.today, last.map { $0.due! + 1 } ?? plan.today), d = s + 6
        if let gd = g.due, gd >= plan.today { d = min(d, gd); s = min(s, d) }
        waits = ""
        if let last, !last.item.done, last.due! < s { waits = last.item.id }
        start = Day.date(SeasonPlan.iso(s)) ?? start
        due = Day.date(SeasonPlan.iso(d)) ?? due
        let ids = [boardId, g.item.subteamId, last?.item.subteamId ?? "", model.profile?.subteamIds.first ?? ""]
        board = ids.first { id in model.boards.contains { $0.id == id } } ?? model.boards.first?.id ?? ""
    }
}

private extension View {
    func planForm(_ title: String, saving: Bool, ready: Bool, action: String = "Add", add: @escaping () -> Void) -> some View {
        modifier(PlanFormBar(title: title, saving: saving, ready: ready, action: action, add: add))
    }
}

private struct PlanFormBar: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let title: String, saving: Bool, ready: Bool, action: String, add: () -> Void
    func body(content: Content) -> some View {
        content.scrollContentBackground(.hidden).appBackground(Brand.violet)
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else { Button(action, action: add).fontWeight(.semibold).disabled(!ready) }
                }
            }
    }
}
