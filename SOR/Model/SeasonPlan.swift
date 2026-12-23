import Foundation

/// The Timeline's forecast: a port of `buildModel` in `mod-timeline` (index.html). Same answers as the website, and as
/// SOR-Android's `SeasonPlan.kt`; change all three together. Days are whole numbers since 1970, so there are no time zones in here.
struct SeasonPlan {
    struct Item {
        var id: String, title = "", subteamId = ""
        var startDate = "", dueDate = "", newDueDate = ""
        var blockedBy: [String] = [], childIds: [String] = []
        var isGoal = false, done = false
    }

    struct Row {
        let item: Item
        /// The plan: what people typed in. A second deadline replaces the due date and moves the start with it; `orig` is the first one.
        var start: Int?, due: Int?, orig: Int?, hasStart = false
        /// The forecast: when it really starts and finishes, given what it waits on.
        var from = 0, finish = 0, slip = 0
        /// The task that holds it back, when that's why it's late.
        var by = ""
        var heldBack = false
        var deps: [String] = [], dependents: [String] = []
        var undated: Bool { due == nil }
        var late: Bool { !item.done && due != nil && slip > 0 }
    }

    let today: Int
    let order: [String]
    private(set) var rows: [String: Row] = [:]

    init(_ items: [Item], today: Int) {
        self.today = today
        order = items.map(\.id)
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
            let t = byId[id]!
            if !seen.insert(id).inserted { return Plan() }
            let orig = t.newDueDate.isEmpty ? nil : Self.day(t.dueDate)
            var due = Self.day(t.newDueDate) ?? Self.day(t.dueDate)
            var start = Self.day(t.startDate)
            if let s = start, let o = orig, let d = due { start = s + d - o }
            if t.isGoal, due == nil || start == nil {
                var ps: [Plan] = []
                for p in parts(t) { let q = planOf(p, &seen); if q.due != nil { ps.append(q) } }
                if !ps.isEmpty {
                    if due == nil { due = ps.map { $0.due! }.max() }
                    if start == nil { start = min(due!, ps.map { $0.start! }.min()!) }
                }
            }
            if due == nil { due = start }
            let ok = start != nil && due != nil && start! <= due!
            let plan = Plan(start: ok ? start : due, due: due, hasStart: ok && !t.isGoal, orig: orig)
            plans[id] = plan
            return plan
        }
        func plan(_ id: String) -> Plan { var seen = Set<String>(); return planOf(id, &seen) }

        struct Cast { var from: Int, finish: Int, slip = 0, by = "", heldBack = false }
        var casts: [String: Cast?] = [:]
        func forecast(_ id: String, _ stack: inout Set<String>) -> Cast? {
            if let c = casts[id] { return c }
            let t = byId[id]!, p = plan(id)
            guard let due = p.due, let planned = p.start else { return nil }
            if stack.contains(id) { return Cast(from: planned, finish: due) } // a loop: don't push
            stack.insert(id)
            var f: Cast
            if t.done { f = Cast(from: planned, finish: min(due, today)) } else {
                var depFinish = Int.min, by = ""
                for d in depsOf(t) { if let c = forecast(d, &stack), c.finish > depFinish { depFinish = c.finish; by = d } }
                var from = planned, finish: Int, held = false
                if t.isGoal, !parts(t).isEmpty {
                    finish = max(due, depFinish)
                    held = depFinish > due
                } else {
                    if depFinish != Int.min {
                        let earliest = depFinish + (p.hasStart ? 1 : 0)
                        if earliest > from { from = earliest; held = true }
                    }
                    finish = from + due - planned
                }
                if finish < today { finish = today }
                f = Cast(from: from, finish: finish, slip: max(0, finish - due), by: held ? by : "", heldBack: held && finish > due)
            }
            stack.remove(id)
            casts[id] = .some(f)
            return f
        }

        for t in items {
            let p = plan(t.id)
            var stack = Set<String>()
            let f = forecast(t.id, &stack)
            var r = Row(item: t, start: p.start, due: p.due, orig: p.orig, hasStart: p.hasStart)
            if let f { r.from = f.from; r.finish = f.finish; r.slip = f.slip; r.by = f.by; r.heldBack = f.heldBack }
            r.deps = depsOf(t)
            r.dependents = dependents[t.id] ?? []
            rows[t.id] = r
        }
    }

    /// Everything late that waits on this one, directly or not.
    func held(behind id: String) -> [Row] { walk(id, \.dependents).compactMap { rows[$0] }.filter(\.late) }
    /// Would `id` waiting on `other` go in a circle?
    func circles(_ id: String, waitingOn other: String) -> Bool { id == other || walk(other, \.deps).contains(id) }

    private func walk(_ id: String, _ key: KeyPath<Row, [String]>) -> [String] {
        var seen = Set<String>(), out: [String] = [], queue = [id]
        while !queue.isEmpty {
            for n in rows[queue.removeFirst()]?[keyPath: key] ?? [] where seen.insert(n).inserted { out.append(n); queue.append(n) }
        }
        return out
    }

    /// Everything a goal is made of, through the priorities inside it.
    func steps(of id: String) -> [String] {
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

    struct Line: Identifiable, Equatable { let id: String; var depth = 0, kids = 0, folded = false }

    /// The Schedule's rows: each goal in date order with its steps under it, then what isn't part of a goal.
    /// `ops`: Business and Outreach, which only show inside a goal that has technical steps.
    func outline(ops: Set<String>, folded: Set<String>) -> (goals: [Line], rest: [Line]) {
        func onTimeline(_ r: Row) -> Bool {
            if !r.item.isGoal { return !ops.contains(r.item.subteamId) }
            let parts = r.item.childIds.compactMap { rows[$0] }
            return parts.isEmpty || parts.contains { !ops.contains($0.item.subteamId) }
        }
        let all = order.compactMap { rows[$0] }
        let inGoal = Set(all.filter { $0.item.isGoal && onTimeline($0) && !($0.item.done && ($0.due ?? 0) < today - 21) }.flatMap { steps(of: $0.item.id) })
        let shown = all.filter { r in
            guard let due = r.due, onTimeline(r) || inGoal.contains(r.item.id) else { return false }
            return !(r.item.done && due < today - 7) || inGoal.contains(r.item.id)
        }
        let here = Set(shown.map(\.item.id))
        var placed = Set<String>(), out: [Line] = []
        func place(_ r: Row, _ depth: Int, _ hide: Bool) {
            guard placed.insert(r.item.id).inserted else { return }
            let kids = r.item.isGoal ? r.item.childIds.filter { here.contains($0) && !placed.contains($0) }.compactMap { rows[$0] }
                .sorted { ($0.start!, $0.due!, $0.item.id) < ($1.start!, $1.due!, $1.item.id) } : []
            let fold = folded.contains(r.item.id)
            if !hide { out.append(Line(id: r.item.id, depth: depth, kids: kids.count, folded: fold)) }
            kids.forEach { place($0, depth + 1, hide || fold) }
        }
        let goals = shown.filter(\.item.isGoal).sorted { ($0.due!, $0.start!, $0.item.id) < ($1.due!, $1.start!, $1.item.id) }
        let nested = Set(goals.flatMap(\.item.childIds))
        goals.filter { !nested.contains($0.item.id) }.forEach { place($0, 0, false) }
        goals.forEach { place($0, 0, false) }
        let rest = shown.filter { !placed.contains($0.item.id) }
            .sorted { ($0.item.done ? 1 : 0, $0.due!, $0.start!, $0.item.title) < ($1.item.done ? 1 : 0, $1.due!, $1.start!, $1.item.title) }
        return (out, rest.map { Line(id: $0.item.id) })
    }

    /// The fields that put a task on these days, as the website writes them (`datePatch`): one with a second deadline moves
    /// that and keeps the original.
    func datePatch(_ id: String, start: Int?, due: Int) -> [String: String] {
        guard let r = rows[id] else { return [:] }
        let second = !r.item.newDueDate.isEmpty && r.orig != nil
        var patch = [second ? "newDueDate" : "dueDate": Self.iso(due)]
        if r.item.isGoal {
            if let s = Self.day(r.item.startDate), s > due { patch["startDate"] = "" }
        } else if let start, !r.item.startDate.isEmpty || start != due {
            patch["startDate"] = Self.iso(second ? start - (due - r.orig!) : start)
        }
        return patch
    }

    // Days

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
}
