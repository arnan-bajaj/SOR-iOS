import Foundation

/// The Timeline's plan: a port of `mod-timeline` (index.html). Same answers as the website, and as SOR-Android's
/// `SeasonPlan.kt`; change all three together. Days are whole numbers since 1970, so there are no time zones in here.
struct SeasonPlan {
    struct Item {
        var id: String, title = "", subteamId = ""
        var startDate = "", dueDate = "", newDueDate = ""
        var blockedBy: [String] = [], childIds: [String] = []
        var isGoal = false, done = false
        /// Out of To Do: someone's on it.
        var active = false
        var position = 0.0, who: [String] = []
    }

    /// start/due: what people typed in. A second deadline replaces the due date and moves the start with it; `orig` is the first
    /// one. A goal without dates takes them from its steps. deps: what it waits on, and a goal's own steps.
    struct Row: Identifiable {
        let item: Item
        let start: Int?, due: Int?, orig: Int?, hasStart: Bool
        let deps: [String], dependents: [String]
        var id: String { item.id }
        var undated: Bool { due == nil }
    }

    let today: Int
    /// In the order the tasks came.
    let order: [String]
    private(set) var rows: [String: Row] = [:]
    private let place: [String: Int]

    init(_ items: [Item], today: Int) {
        self.today = today
        order = items.map(\.id)
        place = Dictionary(items.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        let byId = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func parts(_ t: Item) -> [String] { t.isGoal ? t.childIds.filter { byId[$0] != nil && $0 != t.id } : [] }
        func depsOf(_ t: Item) -> [String] {
            var seen = Set<String>()
            return (t.blockedBy.filter { byId[$0] != nil && $0 != t.id } + parts(t)).filter { seen.insert($0).inserted }
        }
        var dependents: [String: [String]] = [:]
        for t in items { for d in depsOf(t) { dependents[d, default: []].append(t.id) } }

        struct Plan { var start: Int?, due: Int?, hasStart = false, orig: Int? }
        var plans: [String: Plan] = [:]
        func planOf(_ id: String, _ seen: inout Set<String>) -> Plan {
            if let p = plans[id] { return p }
            guard let t = byId[id], seen.insert(id).inserted else { return Plan() }
            let orig = t.newDueDate.isEmpty ? nil : Self.day(t.dueDate)
            var due = Self.day(t.newDueDate) ?? Self.day(t.dueDate)
            var start = Self.day(t.startDate)
            if let s = start, let o = orig, let d = due { start = s + d - o }
            if t.isGoal, due == nil || start == nil {
                var ps: [Plan] = []
                for p in parts(t) { let q = planOf(p, &seen); if q.due != nil { ps.append(q) } }
                if !ps.isEmpty {
                    if due == nil { due = ps.compactMap(\.due).max() }
                    if start == nil { start = min(due!, ps.compactMap(\.start).min()!) }
                }
            }
            if due == nil { due = start }
            var ok = false
            if let s = start, let d = due { ok = s <= d }
            let plan = Plan(start: ok ? start : due, due: due, hasStart: ok && !t.isGoal, orig: orig)
            plans[id] = plan
            return plan
        }
        for t in items {
            var seen = Set<String>()
            let p = planOf(t.id, &seen)
            rows[t.id] = Row(item: t, start: p.start, due: p.due, orig: p.orig, hasStart: p.hasStart, deps: depsOf(t), dependents: dependents[t.id] ?? [])
        }
    }

    private func walk(_ id: String, _ key: KeyPath<Row, [String]>) -> Set<String> {
        var seen = Set<String>(), queue = [id]
        while !queue.isEmpty {
            for n in rows[queue.removeFirst()]?[keyPath: key] ?? [] where seen.insert(n).inserted { queue.append(n) }
        }
        return seen
    }

    /// Would `id` waiting on `other` go in a circle?
    func circles(_ id: String, waitingOn other: String) -> Bool { id == other || walk(other, \.deps).contains(id) }

    /// How many open steps wait for this one, directly or not.
    func waiting(on id: String) -> Int { walk(id, \.dependents).compactMap { rows[$0] }.filter { !$0.item.done && !$0.item.isGoal }.count }

    /// Smallest first by the first key, then the second, then their place on the board.
    private func sorted(_ list: [Row], by key: (Row) -> (Int, Int)) -> [Row] {
        list.sorted { a, b in
            let x = key(a), y = key(b)
            if x != y { return x < y }
            if a.item.position != b.item.position { return a.item.position < b.item.position }
            return (place[a.id] ?? 0) < (place[b.id] ?? 0)
        }
    }
    /// The order steps happen in: by start, then due.
    private func byStart(_ list: [Row]) -> [Row] { sorted(list) { ($0.start ?? Int.max, $0.due ?? Int.max) } }

    // MARK: How each step is doing, in words

    /// One meaning each, everywhere: green done, red overdue, orange dates that don't fit, blue on now, gray later.
    enum Kind: String { case done, late, clash, doing, ready, next }
    /// The dates don't fit: it has to wait for `dep`, and `to` is the first day that works.
    struct Clash { let dep: String, to: Int }
    /// text: said next to its dates. waitsFor: the step it's really waiting for, though its start has come.
    struct Status {
        let kind: Kind
        var text = "", waitsFor: String?, clash: Clash?
    }

    private func openDeps(_ r: Row) -> [Row] { r.deps.compactMap { rows[$0] }.filter { !$0.item.done } }

    /// A step that starts before one it waits on is due, or a goal due before its last step. Only the first one in a chain has it;
    /// what comes after moves along when it's fixed (see `later`).
    private func clash(of r: Row) -> Clash? {
        guard !r.item.done, let due = r.due, due >= today, r.item.isGoal || !r.item.active else { return nil }
        let at = r.item.isGoal ? due : r.start ?? due
        var last: (id: String, due: Int)?
        for d in openDeps(r) { if let x = d.due, x >= today, x > at, x > (last?.due ?? .min) { last = (d.id, x) } }
        return last.map { Clash(dep: $0.id, to: $0.due + (r.hasStart ? 1 : 0)) }
    }

    func status(_ r: Row) -> Status {
        if r.item.done { return Status(kind: .done, text: "Done") }
        guard let due = r.due else { return Status(kind: r.item.active ? .doing : .next, text: "No date yet") }
        if due < today { return Status(kind: .late, text: "\(Self.days(today - due)) overdue") }
        if let c = clash(of: r) { return Status(kind: .clash, text: r.hasStart ? "Starts too early" : "Due too early", clash: c) }
        let soon = due - today < 2 ? "Due \(Self.away(due - today))" : ""
        if r.item.isGoal { return Status(kind: .next, text: soon) }
        if r.item.active { return Status(kind: .doing, text: soon.isEmpty ? "In progress" : soon) }
        if r.hasStart, let s = r.start, s <= today {
            if let dep = openDeps(r).first { return Status(kind: .next, text: soon, waitsFor: dep.id) }
            return Status(kind: .ready, text: soon.isEmpty ? "Time to start" : soon)
        }
        return Status(kind: .next, text: soon)
    }

    // MARK: What's on the page

    /// Everything a goal is made of, through the priorities inside it.
    func parts(of id: String) -> [String] {
        var seen = Set<String>(), out: [String] = []
        func add(_ g: String) {
            for c in rows[g]?.item.childIds ?? [] where c != g && rows[c] != nil && seen.insert(c).inserted {
                out.append(c)
                if rows[c]!.item.isGoal { add(c) }
            }
        }
        add(id)
        return out
    }
    /// The steps themselves, without the priorities they're in, in the order they happen.
    func steps(of id: String) -> [Row] { byStart(parts(of: id).compactMap { rows[$0] }.filter { !$0.item.isGoal }) }

    struct Line: Identifiable { let row: Row, depth: Int; var id: String { row.id } }
    /// id: the goal's, "other" (not part of a goal) or "undated".
    struct Section: Identifiable { let id: String, goal: Row?, title: String, lines: [Line] }

    /// The goals in date order, each with its steps in the order they happen (a subteam's priority inside a team goal is one level
    /// in, with its own steps), then what isn't part of a goal, then what has no date.
    /// ops: Business and Outreach, which only show inside a goal that has technical steps. show: "all", "mine" or a subteam.
    func sections(ops: Set<String>, show: String = "all", me: String = "") -> [Section] {
        func onTimeline(_ r: Row) -> Bool {
            if !r.item.isGoal { return !ops.contains(r.item.subteamId) }
            let parts = r.item.childIds.compactMap { rows[$0] }
            return parts.isEmpty || parts.contains { !ops.contains($0.item.subteamId) }
        }
        func theirs(_ r: Row) -> Bool { show == "all" || (show == "mine" ? r.item.who.contains(me) : r.item.subteamId == show) }
        let all = order.compactMap { rows[$0] }
        let goals = sorted(all.filter { $0.item.isGoal && onTimeline($0) && !($0.item.done && ($0.due ?? 0) < today - 21) }) { ($0.due ?? Int.max, 0) }
        let nested = Set(goals.flatMap(\.item.childIds))
        var placed = Set<String>(), out: [Section] = []
        func collect(_ g: Row, _ depth: Int) -> [Line] {
            var lines: [Line] = []
            for k in byStart(g.item.childIds.compactMap { rows[$0] }) where placed.insert(k.id).inserted {
                if !k.item.isGoal { if theirs(k) { lines.append(Line(row: k, depth: depth)) }; continue }
                let inner = collect(k, depth + 1)
                if !inner.isEmpty || theirs(k) { lines.append(Line(row: k, depth: depth)); lines += inner }
            }
            return lines
        }
        let outer = goals.filter { !nested.contains($0.id) }
        for g in outer + goals where placed.insert(g.id).inserted {
            let lines = collect(g, 0)
            if !lines.isEmpty || theirs(g) { out.append(Section(id: g.id, goal: g, title: g.item.title, lines: lines)) }
        }
        let rest = all.filter { !placed.contains($0.id) && !$0.item.isGoal && onTimeline($0) && theirs($0) }
        let dated = byStart(rest.filter { !$0.undated && !($0.item.done && ($0.due ?? 0) < today - 7) }) // week-old finished work is noise
        let undated = rest.filter { $0.undated && !$0.item.done }
        if !dated.isEmpty { out.append(Section(id: "other", goal: nil, title: goals.isEmpty ? "Tasks" : "Not part of a goal", lines: dated.map { Line(row: $0, depth: 0) })) }
        if !undated.isEmpty { out.append(Section(id: "undated", goal: nil, title: "No date yet", lines: undated.map { Line(row: $0, depth: 0) })) }
        return out
    }

    /// A board's Milestones section: every goal, with the lines `keep` wants under it, one level in for each kept goal above them. A goal
    /// nobody has a line in shows only if it's wanted itself. What isn't part of a goal comes last.
    func milestones(_ keep: (Row) -> Bool) -> [Section] {
        sections(ops: []).compactMap { s in
            var above: [(depth: Int, kept: Bool)] = [], lines: [Line] = []
            for l in s.lines {
                above.removeAll { $0.depth >= l.depth }
                let kept = keep(l.row)
                if kept { lines.append(Line(row: l.row, depth: above.filter { $0.kept }.count)) }
                above.append((l.depth, kept))
            }
            if lines.isEmpty, !(s.goal.map(keep) ?? false) { return nil }
            return Section(id: s.id, goal: s.goal, title: s.id == "other" ? "Not part of a goal" : s.title, lines: lines)
        }
    }

    /// Things to fix: what's overdue, then dates that don't fit. An overdue goal with an overdue step is one thing: the step.
    func problems(_ sections: [Section]) -> [Row] {
        var all: [Row] = []
        for s in sections {
            if let g = s.goal { all.append(g) }
            all += s.lines.map(\.row)
        }
        let late = all.filter { status($0).kind == .late }
        let lateIds = Set(late.map(\.id))
        let clash = all.filter { status($0).kind == .clash }
        func byDue(_ list: [Row]) -> [Row] {
            list.enumerated().sorted { a, b in (a.element.due ?? 0, a.offset) < (b.element.due ?? 0, b.offset) }.map { $0.element }
        }
        return byDue(late.filter { r in !(r.item.isGoal && parts(of: r.id).contains { lateIds.contains($0) }) }) + byDue(clash)
    }

    // MARK: Changing dates

    struct Move { let id: String; var start: Int, due: Int }

    /// Steps after this one that can't start on time once it's on these days, moved just far enough that they can. Goals never
    /// move by themselves, and neither does work that's already going.
    func later(than id: String, start: Int, due: Int) -> [Move] {
        var at = [id: Move(id: id, start: start, due: due)], moved: [String] = [], queue = [id], left = 5000
        while !queue.isEmpty, left > 0 {
            left -= 1
            let cur = queue.removeFirst()
            guard let c = at[cur] else { continue }
            for d in rows[cur]?.dependents ?? [] {
                guard d != id, let r = rows[d], !r.item.done, !r.item.isGoal, !r.item.active, let rs = r.start, let rd = r.due else { continue }
                let p = at[d] ?? Move(id: d, start: rs, due: rd)
                if c.due <= p.start { continue }
                let by = c.due + (r.hasStart ? 1 : 0) - p.start
                if at[d] == nil { moved.append(d) }
                at[d] = Move(id: d, start: p.start + by, due: p.due + by)
                queue.append(d)
            }
        }
        return moved.compactMap { at[$0] }
    }

    /// The fields that put a task on these days, as the website writes them (`datePatch`): one with a second deadline moves that
    /// and keeps the original.
    func datePatch(_ id: String, start: Int?, due: Int) -> [String: String] {
        guard let r = rows[id] else { return [:] }
        let shift = r.item.newDueDate.isEmpty ? nil : r.orig.map { due - $0 } // how far the second deadline is from the first
        var patch = [(shift != nil ? "newDueDate" : "dueDate"): Self.iso(due)]
        if r.item.isGoal {
            if (Self.day(r.item.startDate) ?? due) > due { patch["startDate"] = "" }
        } else if let start, !r.item.startDate.isEmpty || start != due { patch["startDate"] = Self.iso(start - (shift ?? 0)) }
        return patch
    }

    // MARK: Days

    private static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    static func day(_ iso: String) -> Int? {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = utc.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return nil }
        return Int((d.timeIntervalSince1970 / 86400).rounded())
    }
    static func iso(_ day: Int) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(day) * 86400))
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func days(_ n: Int) -> String { "\(n) day\(n == 1 ? "" : "s")" }
    /// "today", "tomorrow", "in 12 days", "3 days ago"
    static func away(_ n: Int) -> String {
        switch n {
        case 0: "today"
        case 1: "tomorrow"
        case -1: "yesterday"
        default: n > 0 ? "in \(n) days" : "\(-n) days ago"
        }
    }
}
