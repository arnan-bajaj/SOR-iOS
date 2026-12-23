import SwiftUI

/// Timeline: the Schedule (each goal and its steps on a chart, with what's running late) and the Pinboard (the same goals as
/// sticky notes, in date order, with competitions where they fall). The website's Timeline, laid out for a phone.
struct SeasonTimelineView: View {
    enum Mode: String, CaseIterable { case schedule = "Schedule", pinboard = "Pinboard" }
    enum Sheet: Identifiable {
        case goal, step(String), task(String)
        var id: String { switch self { case .goal: "goal"; case .step(let g): "step-\(g)"; case .task(let t): "task-\(t)" } }
    }
    @Environment(AppModel.self) private var model
    @AppStorage("timelineMode") private var mode: Mode = .schedule
    @State private var sheet: Sheet?

    var body: some View {
        let plan = model.seasonPlan
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("View", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented)
                if !model.loaded.contains("tasks") && !model.demo { SkeletonRows(count: 4) }
                else if plan.rows.values.contains(where: { $0.item.isGoal || !$0.undated }) {
                    summary(plan)
                    if mode == .pinboard { Pinboard(plan: plan, sheet: $sheet) } else { ScheduleChart(plan: plan, sheet: $sheet) }
                } else { empty }
            }
            .padding(.horizontal, 16).padding(.bottom, 28)
        }
        .appBackground(Brand.violet)
        .navigationTitle("Timeline")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.canEdit { ToolbarItem(placement: .primaryAction) { Button("Add goal", systemImage: "plus") { sheet = .goal } } }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .goal: GoalForm()
            case .step(let id): StepForm(goalId: id)
            case .task(let id): PlanDetail(taskId: id)
            }
        }
        #if DEBUG
        // Test hook for the Simulator: -timeline goal | step:<goal id> | task:<task id>
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            guard let i = args.firstIndex(of: "-timeline"), i + 1 < args.count, sheet == nil else { return }
            let p = args[i + 1].split(separator: ":").map(String.init)
            if p[0] == "pinboard" { mode = .pinboard } else if p[0] == "schedule" { mode = .schedule }
            else if p[0] == "goal" { sheet = .goal } else if p.count > 1 { sheet = p[0] == "step" ? .step(p[1]) : .task(p[1]) }
        }
        #endif
    }

    private func summary(_ plan: SeasonPlan) -> some View {
        let goals = plan.rows.values.filter { $0.item.isGoal && !$0.item.done }
        let steps = Set(plan.rows.values.filter(\.item.isGoal).flatMap { plan.steps(of: $0.item.id) }).compactMap { plan.rows[$0] }.filter { !$0.item.isGoal }
        let late = goals.filter(\.late).count
        return VStack(spacing: 10) {
            if let c = model.nextCompetition {
                let n = max(0, Day.until(c.dayKey) ?? 0)
                HStack(spacing: 12) {
                    Image(systemName: "trophy.fill").foregroundStyle(Brand.amber)
                    Text("\(n) day\(n == 1 ? "" : "s")").font(.headline).monospacedDigit()
                    Text("to \(c.title)").font(.subheadline).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .padding(14).glass(18)
            }
            HStack(spacing: 10) {
                StatTile(value: "\(goals.count - late) of \(goals.count)", label: "goals on track", systemImage: "target", color: late > 0 ? .red : .green)
                StatTile(value: "\(steps.filter(\.item.done).count) of \(steps.count)", label: "steps done", systemImage: "checkmark", color: Brand.blue)
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: "flag.checkered").font(.largeTitle).foregroundStyle(Brand.violet)
            Text("Nothing planned yet").font(.headline)
            Text(model.canEdit ? "Start with something big the team has to reach, then add the steps to get there. Leads can also start from a ready-made kickoff plan on the website's Timeline."
                               : "The season's goals show up here once someone adds them.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if model.canEdit { Button("Add a goal") { sheet = .goal }.buttonStyle(.borderedProminent).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity).padding(28).glass(22)
    }
}

// MARK: - Words

private func short(_ day: Int) -> String { Day.date(SeasonPlan.iso(day))?.formatted(.dateTime.month(.abbreviated).day()) ?? "" }
private func span(_ a: Int, _ b: Int) -> String {
    if a == b { return short(b) }
    let same = SeasonPlan.iso(a).prefix(7) == SeasonPlan.iso(b).prefix(7)
    return "\(short(a)) – \(same ? String(Int(SeasonPlan.iso(b).suffix(2))!) : short(b))"
}

private extension SeasonPlan {
    private func late(_ r: Row) -> String { "\(r.slip) day\(r.slip == 1 ? "" : "s") late" }
    /// "5 days late, waiting on Choose the final concept", or nil when it's on time.
    func trouble(_ r: Row) -> String? {
        guard r.late else { return nil }
        if r.heldBack, let by = rows[r.by] { return "\(late(r)), waiting on \(by.item.title)" }
        return late(r)
    }
}

private struct StateIcon: View {
    let row: SeasonPlan.Row
    let color: Color
    var body: some View {
        Image(systemName: row.item.done ? "checkmark.circle.fill" : row.late ? "exclamationmark.circle.fill" : row.item.isGoal ? "target" : "circle")
            .foregroundStyle(row.item.done ? .green : row.late ? .red : color)
            .accessibilityLabel(row.item.done ? "Done" : row.late ? "Late" : row.item.isGoal ? "Goal" : "Open")
    }
}

// MARK: - Schedule

/// One chart that scrolls sideways. Each row's title stays put above its bar, so it can always be read.
private struct ScheduleChart: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var still
    let plan: SeasonPlan
    @Binding var sheet: SeasonTimelineView.Sheet?
    @AppStorage("timelineFolded") private var foldedIds = ""
    @AppStorage("timelineZoom") private var zoom = "season"
    @State private var viewW = 360.0
    @ScaledMetric(relativeTo: .subheadline) private var rowH = 66.0
    private let headH = 46.0

    private enum Item: Identifiable {
        case line(SeasonPlan.Line), rest(Int)
        var id: String { switch self { case .line(let l): l.id; case .rest: "rest" } }
    }

    var body: some View {
        let folded = Set(foldedIds.split(separator: " ").map(String.init))
        let out = plan.outline(ops: model.opsSubteams, folded: folded)
        let items: [Item] = out.goals.map(Item.line) + (out.rest.isEmpty ? [] : (out.goals.isEmpty ? [] : [.rest(out.rest.count)]) + out.rest.map(Item.line))
        let shown = (out.goals + out.rest).compactMap { plan.rows[$0.id] }
        let comps = model.events.filter { $0.isCompetition && !$0.isNotCompeting }.compactMap { c in SeasonPlan.day(c.dayKey).map { (day: $0, title: c.title) } }
        let nextComp = comps.map(\.day).filter { $0 >= plan.today }.min()
        let first = min(shown.map { $0.start! }.min() ?? plan.today, plan.today) - 7
        let lo = first - weekday(first)
        let hi = max(shown.map { max($0.due!, $0.finish) }.max() ?? 0, nextComp ?? 0, plan.today + 21) + 10
        let fit = viewW / Double(hi - lo) // the whole season, edge to edge
        let scale = zoom == "days" ? 26 : zoom == "weeks" ? max(11, fit) : fit
        let width = Double(hi - lo) * scale, height = headH + Double(items.count) * rowH

        VStack(alignment: .leading, spacing: 10) {
            ScrollViewReader { scroll in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Picker("Zoom", selection: $zoom) { Text("Season").tag("season"); Text("Weeks").tag("weeks"); Text("Days").tag("days") }.pickerStyle(.segmented)
                        Button("Today") { withAnimation(still ? nil : .smooth) { scroll.scrollTo("today", anchor: UnitPoint(x: 0.25, y: 0)) } }
                            .buttonStyle(.bordered).buttonBorderShape(.capsule)
                    }
                    ZStack(alignment: .topLeading) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            ZStack(alignment: .topLeading) {
                                grid(lo: lo, hi: hi, scale: scale, comps: comps, rows: items.count)
                                Color.clear.frame(width: 1, height: 1).id("today").padding(.leading, Double(plan.today - lo) * scale)
                                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                                    if case .line(let l) = item, let r = plan.rows[l.id] {
                                        bar(r, lo: lo, scale: scale).frame(width: width, height: rowH, alignment: .topLeading)
                                            .contentShape(Rectangle())
                                            .onTapGesture { sheet = .task(l.id) }
                                            .offset(y: headH + Double(i) * rowH)
                                            .accessibilityHidden(true)
                                    }
                                }
                            }
                            .frame(width: width, height: height, alignment: .topLeading)
                        }
                        VStack(spacing: 0) {
                            ForEach(items) { item in
                                Group {
                                    switch item {
                                    case .line(let l): if let r = plan.rows[l.id] { label(l, r, folded) }
                                    case .rest(let n):
                                        Text("Not part of a goal · \(n)").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                                            .padding(.leading, 14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).allowsHitTesting(false)
                                    }
                                }
                                .frame(height: rowH, alignment: .top)
                            }
                        }
                        .padding(.top, headH)
                    }
                    .frame(height: height)
                    .onGeometryChange(for: Double.self) { $0.size.width } action: { viewW = $0 }
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .glass(20)
                }
                .onAppear { scroll.scrollTo("today", anchor: UnitPoint(x: 0.25, y: 0)) }
                .onChange(of: zoom) { scroll.scrollTo("today", anchor: UnitPoint(x: 0.25, y: 0)) }
            }
            Text("Tap a row to change its dates or what it waits on. Red is how far it slips.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func weekday(_ day: Int) -> Int { ((day + 3) % 7 + 7) % 7 } // Monday is 0

    /// The dates at the top, and lines down the bars only: nothing runs through the words.
    private func grid(lo: Int, hi: Int, scale: Double, comps: [(day: Int, title: String)], rows: Int) -> some View {
        Canvas { ctx, size in
            func line(_ day: Int, _ color: Color, _ w: Double, from: Double) {
                let x = Double(day - lo) * scale
                var p = Path(CGRect(x: x - w / 2, y: from, width: w, height: headH - from))
                for r in 0..<rows { p.addRect(CGRect(x: x - w / 2, y: headH + Double(r + 1) * rowH - 26, width: w, height: 24)) }
                ctx.fill(p, with: .color(color))
            }
            var lastTick = -100.0, lastMonth = -200.0
            for d in lo..<hi {
                let x = Double(d - lo) * scale, iso = SeasonPlan.iso(d)
                if weekday(d) == 0 {
                    line(d, .secondary.opacity(0.16), 1, from: headH - 6)
                    if x - lastTick >= 46, x > 10, x < size.width - 10, abs(x - Double(plan.today - lo) * scale) > 34 { // not under the word Today
                        ctx.draw(Text(iso.suffix(2).replacingOccurrences(of: "^0", with: "", options: .regularExpression)).font(.caption2).foregroundStyle(.secondary), at: CGPoint(x: x, y: 32))
                        lastTick = x
                    }
                }
                if d == lo || iso.hasSuffix("-01"), let date = Day.date(iso) {
                    if x - lastMonth > 82, x < size.width - 70 {
                        ctx.draw(Text(date.formatted(.dateTime.month(.wide))).font(.caption.weight(.bold)), at: CGPoint(x: x + 6, y: 13), anchor: .leading)
                        lastMonth = x
                    }
                }
            }
            for c in comps where c.day >= lo && c.day < hi {
                line(c.day, Brand.amber.opacity(0.55), 1.5, from: headH - 4)
                ctx.draw(Text(Image(systemName: "trophy.fill")).font(.caption2).foregroundStyle(Brand.amber), at: CGPoint(x: Double(c.day - lo) * scale, y: headH - 14))
            }
            line(plan.today, .red.opacity(0.55), 1.5, from: headH - 4)
            ctx.draw(Text("Today").font(.caption2.weight(.bold)).foregroundStyle(.red), at: CGPoint(x: Double(plan.today - lo) * scale, y: headH - 14))
        }
        .accessibilityHidden(true)
    }

    /// The bar under the title: what's planned, and in red how far it's really pushed.
    private func bar(_ r: SeasonPlan.Row, lo: Int, scale: Double) -> some View {
        let color = r.item.isGoal ? Brand.blue : model.subteam(r.item.subteamId)?.color ?? Brand.blue
        let x = Double(r.start! - lo) * scale, w = max(10, Double(r.due! - r.start! + 1) * scale)
        let y = rowH - 20
        let kids = r.item.childIds.compactMap { plan.rows[$0] }
        let part = r.item.done ? 1 : kids.isEmpty ? 0 : Double(kids.filter(\.item.done).count) / Double(kids.count)
        return ZStack(alignment: .topLeading) {
            if r.late, r.finish > r.due! {
                Capsule().fill(.red.opacity(0.28)).overlay(Capsule().strokeBorder(.red.opacity(0.7), lineWidth: 1))
                    .frame(width: Double(r.finish - r.start! + 1) * scale, height: r.item.isGoal ? 6 : 12).offset(x: x, y: y + (r.item.isGoal ? 3 : 0))
            }
            if r.item.isGoal {
                Capsule().fill(color.opacity(0.3)).frame(width: w, height: 6).offset(x: x, y: y + 3)
                Capsule().fill(color).frame(width: w * part, height: 6).offset(x: x, y: y + 3)
                RoundedRectangle(cornerRadius: 3).fill(r.item.done ? .green : r.late ? .red : color).frame(width: 13, height: 13).rotationEffect(.degrees(45)).offset(x: x + w - 7, y: y - 0.5)
            } else {
                Capsule().fill(color.opacity(r.item.done ? 0.3 : started(r) ? 1 : 0.55)).frame(width: w, height: 12).offset(x: x, y: y)
            }
        }
    }

    private func started(_ r: SeasonPlan.Row) -> Bool { (model.task(r.item.id)?.columnId ?? "todo") != "todo" }

    private func label(_ l: SeasonPlan.Line, _ r: SeasonPlan.Row, _ folded: Set<String>) -> some View {
        let color = r.item.isGoal ? Brand.blue : model.subteam(r.item.subteamId)?.color ?? Brand.blue
        let kids = r.item.childIds.compactMap { plan.rows[$0] }
        let when = r.item.isGoal ? "Due \(short(r.due!))" + (kids.isEmpty ? "" : " · \(kids.filter(\.item.done).count) of \(kids.count) done")
                                 : [span(r.start!, r.due!), model.subteam(r.item.subteamId)?.name ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        return HStack(alignment: .top, spacing: 8) {
            if l.kids > 0 {
                Button {
                    var f = folded
                    if f.remove(l.id) == nil { f.insert(l.id) }
                    withAnimation(still ? nil : .smooth) { foldedIds = f.sorted().joined(separator: " ") }
                } label: {
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).rotationEffect(.degrees(l.folded ? 0 : 90)).foregroundStyle(.secondary)
                        .frame(width: 34, height: 38).contentShape(Rectangle())
                }
                .buttonStyle(.plain).padding(.trailing, -8).padding(.vertical, -8)
                .accessibilityLabel(l.folded ? "Show steps" : "Hide steps")
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    StateIcon(row: r, color: color).font(.footnote)
                    Text(r.item.title).font(r.item.isGoal ? .subheadline.weight(.bold) : .subheadline.weight(.medium))
                        .strikethrough(r.item.done)
                        .foregroundStyle(r.item.done ? .secondary : .primary).lineLimit(1).minimumScaleFactor(0.75)
                }
                Text(plan.trouble(r) ?? when).font(.caption).foregroundStyle(r.late ? .red : .secondary).lineLimit(1)
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { sheet = .task(l.id) }
            Spacer(minLength: 0)
            if r.item.isGoal, model.canEdit {
                Button { sheet = .step(l.id) } label: {
                    Image(systemName: "plus").font(.footnote.weight(.bold)).frame(width: 30, height: 30).background(Color.secondary.opacity(0.16), in: Circle())
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).padding(-7).accessibilityLabel("Add a step to \(r.item.title)")
            }
        }
        .padding(.top, 8).padding(.leading, l.kids > 0 ? 4 : 14 + Double(l.depth) * 16).padding(.trailing, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .top) { Rectangle().fill(.secondary.opacity(l.depth == 0 ? 0.22 : 0.1)).frame(height: 1).allowsHitTesting(false) }
    }
}

// MARK: - Pinboard

private let noteTints: [Color] = [Brand.amber, Brand.blue, Brand.violet, .green, .pink]

private struct Pinboard: View {
    @Environment(AppModel.self) private var model
    let plan: SeasonPlan
    @Binding var sheet: SeasonTimelineView.Sheet?

    /// Team goals, plus subteam priorities that aren't part of one, in date order. Done ones stay up for two weeks.
    private var goals: [SeasonPlan.Row] {
        let all = plan.order.compactMap { plan.rows[$0] }.filter(\.item.isGoal)
        let inTeamGoal = Set(all.filter { $0.item.subteamId == "goals" }.flatMap(\.item.childIds))
        let fortnight = Date().addingTimeInterval(-14 * 86400).timeIntervalSince1970 * 1000
        return all.filter { ($0.item.subteamId == "goals" || !inTeamGoal.contains($0.item.id)) && (!$0.item.done || (model.task($0.item.id)?.updatedAt ?? 0) > fortnight) }
            .sorted { ($0.due ?? .max, $0.item.id) < ($1.due ?? .max, $1.item.id) }
    }

    enum Entry { case goal(SeasonPlan.Row, Int), comp(CalEvent) }

    /// Competitions sit in the line where they fall.
    private var entries: [Entry] {
        let comps = model.upcoming.filter { $0.isCompetition && !$0.isNotCompeting }
        var out: [Entry] = [], ci = 0
        for (n, g) in goals.enumerated() {
            while ci < comps.count, let due = g.due, comps[ci].dayKey <= SeasonPlan.iso(due) { out.append(.comp(comps[ci])); ci += 1 }
            out.append(.goal(g, n))
        }
        if ci < comps.count, goals.last?.due != nil { out.append(.comp(comps[ci])) }
        return out
    }

    var body: some View {
        VStack(spacing: 18) {
            if goals.isEmpty { Text("No goals yet. Add one to pin it up here.").font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(28).glass(22) }
            ForEach(Array(entries.enumerated()), id: \.offset) { i, e in
                switch e {
                case .goal(let g, let n): note(g, n, left: i % 2 == 0)
                case .comp(let c): compBand(c)
                }
            }
        }
    }

    private func note(_ g: SeasonPlan.Row, _ n: Int, left: Bool) -> some View {
        let team = g.item.subteamId == "goals"
        let tint = team ? noteTints[n % noteTints.count] : model.subteam(g.item.subteamId)?.color ?? Brand.blue
        let parts = g.item.childIds.compactMap { plan.rows[$0] }.sorted { ($0.start ?? .max, $0.due ?? .max, $0.item.id) < ($1.start ?? .max, $1.due ?? .max, $1.item.id) }
        let done = parts.filter(\.item.done).count
        return VStack(alignment: .leading, spacing: 10) {
            Button { sheet = .task(g.item.id) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(String(format: "%02d", n + 1)).font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(tint.opacity(0.9))
                        Spacer()
                        Image(systemName: "pin.fill").foregroundStyle(.red).rotationEffect(.degrees(30)).font(.title3)
                    }
                    Text(g.item.title).font(.title3.weight(.bold)).multilineTextAlignment(.leading).strikethrough(g.item.done)
                    Text((team ? "Team goal" : "\(model.subteam(g.item.subteamId)?.name ?? "Subteam") priority") + " · " + (g.item.done ? "done" : g.due.map { "due \(short($0))" } ?? "no date yet"))
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    if let t = plan.trouble(g) { Text(t).font(.caption.weight(.semibold)).foregroundStyle(.red).multilineTextAlignment(.leading) }
                    if !parts.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView(value: Double(done), total: Double(parts.count)).tint(tint)
                            Text("\(done) of \(parts.count)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [tint.opacity(0.34), tint.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .background(Color.row, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(tint.opacity(0.35), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
                .rotationEffect(.degrees(left ? -1.2 : 1.2))
            }
            .buttonStyle(PressableStyle())
            .foregroundStyle(.primary)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(parts, id: \.item.id) { p in
                    Button { sheet = .task(p.item.id) } label: { PlanRow(plan: plan, row: p) }.buttonStyle(.plain)
                }
                if model.canEdit, !g.item.done {
                    Button("Add a step", systemImage: "plus") { sheet = .step(g.item.id) }.font(.subheadline.weight(.medium)).padding(.vertical, 8)
                }
            }
            .padding(.leading, 14)
        }
    }

    private func compBand(_ c: CalEvent) -> some View {
        let days = max(0, Day.until(c.dayKey) ?? 0)
        return HStack(spacing: 10) {
            Image(systemName: "trophy.fill")
            VStack(alignment: .leading, spacing: 1) {
                Text(c.title).font(.subheadline.weight(.bold))
                Text("\(c.startDate.formatted(.dateTime.weekday(.abbreviated).month().day())) · in \(days) days").font(.caption)
            }
            Spacer()
        }
        .foregroundStyle(.white)
        .padding(12)
        .background(Brand.wash(Brand.red), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A task in a list: its state, name, subteam, who's on it and when it's due.
private struct PlanRow: View {
    @Environment(AppModel.self) private var model
    let plan: SeasonPlan
    let row: SeasonPlan.Row
    var body: some View {
        let who = (model.task(row.item.id)?.assigneeUids ?? []).compactMap { model.person($0)?.firstName }.prefix(2).joined(separator: ", ")
        let when = row.item.done ? "done" : row.undated ? "no date yet" : span(row.start!, row.due!)
        HStack(alignment: .top, spacing: 10) {
            StateIcon(row: row, color: model.subteam(row.item.subteamId)?.color ?? .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.item.title).font(.subheadline.weight(.medium)).strikethrough(row.item.done).foregroundStyle(row.item.done ? .secondary : .primary)
                Text(plan.trouble(row) ?? [model.subteam(row.item.subteamId)?.name ?? "", who, when].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(row.late ? .red : .secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6).contentShape(Rectangle())
    }
}

// MARK: - One task on the plan

/// What a tap on the chart opens: its dates, what it waits on and what waits for it.
private struct PlanDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let taskId: String
    @State private var start = Date()
    @State private var due = Date()
    @State private var picking = false
    @State private var adding = false
    @State private var note: Note?

    struct Note { let text: String, changes: [AppModel.TaskChange]; var held = 0 }

    var body: some View {
        let plan = model.seasonPlan
        NavigationStack {
            Group {
                if let r = plan.rows[taskId] { form(plan, r) } else { ContentUnavailableView("This task is gone", systemImage: "trash") }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .navigationDestination(for: TaskItem.self) { TaskDetailView(taskId: $0.id) }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .onAppear { reset() }
    }

    private func form(_ plan: SeasonPlan, _ r: SeasonPlan.Row) -> some View {
        let goal = r.item.isGoal
        let links = (goal ? r.item.childIds : r.item.blockedBy).compactMap { plan.rows[$0] }
            .sorted { ($0.start ?? .max, $0.due ?? .max, $0.item.id) < ($1.start ?? .max, $1.due ?? .max, $1.item.id) }
        let after = r.dependents.compactMap { plan.rows[$0] }
        return List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(r.item.title).font(.title3.weight(.bold))
                    Text(goal ? (r.item.subteamId == "goals" ? "Team goal" : "\(model.subteam(r.item.subteamId)?.name ?? "Subteam") priority") : model.subteam(r.item.subteamId)?.name ?? "")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let t = plan.trouble(r) { Label(t, systemImage: "exclamationmark.circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(.red) }
                }
                if let t = model.task(taskId) { NavigationLink("Open the full task", value: t) }
            }
            .listRowBackground(Color.row)
            Section {
                if model.canEdit {
                    if !goal { DatePicker("Starts", selection: $start, displayedComponents: .date) }
                    DatePicker("Due", selection: $due, in: (goal ? .distantPast : start)..., displayedComponents: .date)
                    if changed(r) { Button("Save dates") { save(goal) }.fontWeight(.semibold) }
                } else {
                    if !goal, let s = r.start { LabeledContent("Starts", value: short(s)) }
                    LabeledContent("Due", value: r.due.map(short) ?? "No date yet")
                }
                if let o = r.orig, o != r.due { LabeledContent("First deadline", value: short(o)) }
                if let note { noteRow(note) }
            }
            .listRowBackground(Color.row)
            Section(goal ? "Its steps" : "Waits on") {
                ForEach(links, id: \.item.id) { l in link(plan, l) }
                if links.isEmpty { Text(goal ? "No steps yet" : "Nothing. It can start any time.").foregroundStyle(.secondary) }
                if model.canEdit {
                    if goal { Button("Add a step", systemImage: "plus") { adding = true } }
                    Button(goal ? "Choose from existing tasks" : "Change what it waits on") { picking = true }
                }
            }
            .listRowBackground(Color.row)
            if !after.isEmpty {
                Section("Needed by") { ForEach(after, id: \.item.id) { l in link(plan, l) } }.listRowBackground(Color.row)
            }
        }
        .scrollContentBackground(.hidden).appBackground(Brand.violet)
        .sheet(isPresented: $adding) { StepForm(goalId: taskId) }
        .sheet(isPresented: $picking) {
            TaskPicker(title: goal ? "Its steps" : "Waits on", selected: goal ? r.item.childIds : r.item.blockedBy, exclude: taskId) { ids in
                if let c = model.setLinks(taskId, goal ? "childIds" : "blockedBy", ids) { note = Note(text: "Saved", changes: c) }
                else { note = Note(text: "Not saved: one of those already waits on this one, so it would go in a circle.", changes: []) }
            }
        }
    }

    @ViewBuilder private func link(_ plan: SeasonPlan, _ l: SeasonPlan.Row) -> some View {
        if let t = model.task(l.item.id) { NavigationLink(value: t) { PlanRow(plan: plan, row: l) } }
    }

    private func noteRow(_ n: Note) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(n.held == 0 ? n.text : "\(n.text). \(n.held) later one\(n.held == 1 ? "" : "s") can't start on time.").font(.subheadline)
            if !n.changes.isEmpty {
                HStack {
                    if n.held > 0 {
                        Button(n.held == 1 ? "Move it too" : "Move them too") {
                            let moves = model.moveHeld(behind: taskId, after: n.changes)
                            note = Note(text: "Moved \(moves.count) later one\(moves.count == 1 ? "" : "s")", changes: moves + n.changes)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    Button("Undo") { model.apply(n.changes, undo: true); note = nil; reset() }.buttonStyle(.bordered)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func reset() {
        guard let r = model.seasonPlan.rows[taskId] else { return }
        let today = SeasonPlan.day(Day.iso())!
        due = Day.date(SeasonPlan.iso(r.due ?? today + 7)) ?? Date()
        start = Day.date(SeasonPlan.iso(r.start ?? today)) ?? Date()
    }

    private func changed(_ r: SeasonPlan.Row) -> Bool {
        SeasonPlan.day(Day.iso(due)) != r.due || (!r.item.isGoal && SeasonPlan.day(Day.iso(start)) != r.start)
    }

    private func save(_ goal: Bool) {
        let s = SeasonPlan.day(Day.iso(start))!, d = SeasonPlan.day(Day.iso(due))!
        guard let out = model.setDays(taskId, start: goal ? nil : min(s, d), due: d) else { return }
        note = Note(text: goal || s == d ? "Now due \(short(d))" : "Now \(span(s, d))", changes: out.changes, held: out.held)
    }
}

// MARK: - Adding

private struct GoalForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var due = Date().addingTimeInterval(21 * 86400)
    @State private var board = "goals"
    @State private var saving = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Robot designed", text: $title, axis: .vertical).font(.title3).focused($focused) }
                    footer: { Text("Something big the team has to reach. Add the steps to get there next.") }
                Section {
                    DatePicker("Due", selection: $due, displayedComponents: .date)
                    Picker("Whose goal", selection: $board) {
                        Text("The whole team").tag("goals")
                        ForEach(model.boards) { Text($0.name).tag($0.id) }
                    }
                } footer: { if let c = model.nextCompetition { Text("\(c.title) is \(Day.pretty(c.dayKey)).") } }
            }
            .planForm("Add a goal", saving: saving, ready: !title.trimmingCharacters(in: .whitespaces).isEmpty) {
                saving = true
                Task {
                    do { try await model.addGoal(title: title.trimmingCharacters(in: .whitespacesAndNewlines), due: Day.iso(due), subteamId: board); dismiss() }
                    catch { model.toast = AppModel.friendly(error); saving = false }
                }
            }
            .onAppear { if let c = model.nextCompetition, let d = Day.date(c.dayKey) { due = d }; focused = true }
        }
    }
}

/// A step starts out right after the goal's last one, waiting on it: usually only the name needs typing.
private struct StepForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let goalId: String
    @State private var title = ""
    @State private var board = ""
    @State private var start = Date()
    @State private var due = Date()
    @State private var waits = ""
    @State private var who: [String] = []
    @State private var pickingPeople = false
    @State private var saving = false
    @FocusState private var focused: Bool

    var body: some View {
        let plan = model.seasonPlan
        let steps = plan.steps(of: goalId).compactMap { plan.rows[$0] }.filter { !$0.item.done }
        NavigationStack {
            Form {
                Section { TextField("What has to get done", text: $title, axis: .vertical).font(.title3).focused($focused) }
                    footer: { if let g = plan.rows[goalId] { Text("For “\(g.item.title)”\(g.due.map { ", due \(short($0))" } ?? "").") } }
                Section {
                    Picker("Subteam", selection: $board) { ForEach(model.boards) { Text($0.name).tag($0.id) } }
                    DatePicker("Starts", selection: $start, displayedComponents: .date)
                    DatePicker("Due", selection: $due, in: start..., displayedComponents: .date)
                    Picker("Can't start until", selection: $waits) {
                        Text("Any time").tag("")
                        ForEach(steps, id: \.item.id) { Text("\($0.item.title) is done").tag($0.item.id) }
                    }
                    Button { pickingPeople = true } label: {
                        LabeledContent("Who", value: who.isEmpty ? "Decide later" : who.compactMap { model.person($0)?.firstName }.joined(separator: ", ")).foregroundStyle(.primary)
                    }
                }
            }
            .planForm("Add a step", saving: saving, ready: !title.trimmingCharacters(in: .whitespaces).isEmpty && !board.isEmpty) {
                saving = true
                Task {
                    do {
                        try await model.addStep(to: goalId, title: title.trimmingCharacters(in: .whitespacesAndNewlines), subteamId: board,
                                                start: Day.iso(min(start, due)), due: Day.iso(due), waitsOn: waits, who: who)
                        dismiss()
                    } catch { model.toast = AppModel.friendly(error); saving = false }
                }
            }
            .sheet(isPresented: $pickingPeople) { PeoplePicker(selected: who) { who = $0 } }
            .onAppear { if board.isEmpty { fill(plan) }; focused = true }
        }
    }

    private func fill(_ plan: SeasonPlan) {
        guard let g = plan.rows[goalId] else { return }
        let last = plan.steps(of: goalId).compactMap { plan.rows[$0] }.filter { $0.due != nil && !$0.item.isGoal }.max { ($0.due!, $0.item.id) < ($1.due!, $1.item.id) }
        var s = max(plan.today, last.map { $0.due! + 1 } ?? plan.today), d = s + 6
        if let gd = g.due, gd >= plan.today { d = min(d, gd); s = min(s, d) }
        if let last, !last.item.done, last.due! < s { waits = last.item.id }
        start = Day.date(SeasonPlan.iso(s)) ?? start
        due = Day.date(SeasonPlan.iso(d)) ?? due
        let ids = [g.item.subteamId, last?.item.subteamId ?? "", model.profile?.subteamIds.first ?? ""]
        board = ids.first { id in model.boards.contains { $0.id == id } } ?? model.boards.first?.id ?? ""
    }
}

private extension View {
    func planForm(_ title: String, saving: Bool, ready: Bool, add: @escaping () -> Void) -> some View { modifier(PlanFormBar(title: title, saving: saving, ready: ready, add: add)) }
}

private struct PlanFormBar: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let title: String, saving: Bool, ready: Bool, add: () -> Void
    func body(content: Content) -> some View {
        content.scrollContentBackground(.hidden).appBackground(Brand.violet)
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else { Button("Add", action: add).fontWeight(.semibold).disabled(!ready) }
                }
            }
    }
}
