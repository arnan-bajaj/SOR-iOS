import FirebaseFirestore
import Foundation

/// The Timeline's plan and the changes people make to it. Every write is the website's (`mod-timeline` in index.html).
extension AppModel {
    /// This season's tasks as a plan: what's on now, what's next and what has to be fixed.
    var seasonPlan: SeasonPlan {
        SeasonPlan(tasks.map {
            .init(id: $0.id, title: $0.title, subteamId: $0.subteamId, startDate: $0.startDate, dueDate: $0.dueDate, newDueDate: $0.newDueDate,
                  blockedBy: $0.blockedBy, childIds: $0.childIds, isGoal: $0.isGoal, done: isDone($0),
                  active: !$0.columnId.isEmpty && $0.columnId != "todo", position: $0.position, who: $0.assigneeUids)
        }, today: SeasonPlan.day(Day.iso())!)
    }

    /// Milestones are what the Timeline's goals are made of. Each has a project manager instead of owners (saved in assigneeUids all the
    /// same, so My Work, Slack and notifications reach them), and sits in the Milestones section of its board, not in the columns.
    /// Cards without the field count when they look like the Timeline made them: part of a goal, with a start and a due date.
    /// isMilestone in index.html; change it, this and SOR-Android together.
    func isMilestone(_ t: TaskItem) -> Bool {
        if t.isGoal { return false }
        if let m = t.milestone { return m }
        return !t.startDate.isEmpty && !t.effectiveDue.isEmpty && tasks.contains { $0.isGoal && $0.childIds.contains(t.id) }
    }
    /// Everything on the plan: goals and milestones.
    func onPlan(_ t: TaskItem) -> Bool { t.isGoal || isMilestone(t) }

    /// The Milestones section of a board ("mine": the ones you're a project manager or backup of).
    func boardMilestones(_ boardId: String, onlyMine: Bool = false, _ plan: SeasonPlan) -> [SeasonPlan.Section] {
        plan.milestones { r in
            guard let t = task(r.id), onPlan(t) else { return false }
            if boardId == "mine" { return t.assigneeUids.contains(uid) || t.backupUids.contains(uid) }
            return t.subteamId == boardId && (!onlyMine || t.assigneeUids.contains(uid))
        }
    }

    /// How a milestone sits against the competition it's for: "12 days before Silicon Valley Regional".
    func leadTime(_ iso: String) -> String {
        guard let due = SeasonPlan.day(iso) else { return "" }
        let comps = events.filter { $0.isCompetition && !$0.isNotCompeting }.compactMap { e in SeasonPlan.day(e.dayKey).map { (day: $0, title: e.title) } }
        guard let c = comps.filter({ $0.day >= due }).min(by: { $0.day < $1.day }) else { return "" }
        return c.day == due ? "The day \(c.title) starts." : "\(SeasonPlan.days(c.day - due)) before \(c.title)."
    }

    /// Business and Outreach, the subteams the Operations VP covers: on the Timeline only inside a goal with technical milestones.
    var opsSubteams: Set<String> {
        let ids = settings["leadership"]?.docs("positions").first { $0.str("id") == "ovp" }?.strs("subteamIds") ?? []
        return Set(ids.isEmpty ? ["biz", "media"] : ids)
    }

    /// One change to one task, and what it was before.
    struct TaskChange { let id: String, patch: Doc, before: Doc }

    private func change(_ id: String, _ patch: Doc) -> TaskChange? {
        guard let t = task(id) else { return nil }
        let was: Doc = ["dueDate": t.dueDate, "newDueDate": t.newDueDate, "startDate": t.startDate, "columnId": t.columnId, "blockedBy": t.blockedBy, "childIds": t.childIds]
        return TaskChange(id: id, patch: patch, before: was.filter { patch[$0.key] != nil })
    }

    /// Writes them together: all of them or none.
    func apply(_ changes: [TaskChange], undo: Bool = false) {
        let stamp: Doc = ["updatedAt": nowMs, "updatedBy": uid]
        let writes = changes.map { ($0.id, (undo ? $0.before : $0.patch).merging(stamp) { a, _ in a }) }
        if demo {
            for (id, p) in writes { if let t = task(id) { update(t, p) } }
            return
        }
        let batch = db.batch()
        for (id, p) in writes { batch.updateData(p, forDocument: db.document("tasks/\(id)")) }
        batch.commit { [weak self] err in MainActor.assumeIsolated { if let err { self?.toast = Self.friendly(err) } } }
    }

    /// New days for a task, and for the milestones after it that couldn't start on time any more. Returns the changes (for Undo) and how
    /// many later ones moved with it.
    func setDays(_ id: String, start: Int?, due: Int) -> (changes: [TaskChange], later: Int)? {
        let plan = seasonPlan
        guard let r = plan.rows[id], let c = change(id, plan.datePatch(id, start: start, due: due)) else { return nil }
        let later = r.item.isGoal ? [] : plan.later(than: id, start: start ?? due, due: due).compactMap { change($0.id, plan.datePatch($0.id, start: $0.start, due: $0.due)) }
        apply([c] + later)
        return ([c] + later, later.count)
    }

    /// Into Done, from the Timeline's things to fix.
    func markDone(_ id: String) -> [TaskChange] {
        guard let c = change(id, ["columnId": doneColumnId]) else { return [] }
        apply([c])
        return [c]
    }

    /// What it waits on, or what a goal is made of. Nil if that would go in a circle.
    func setLinks(_ id: String, _ field: String, _ ids: [String]) -> [TaskChange]? {
        let plan = seasonPlan
        let had = Set(plan.rows[id].map { field == "childIds" ? $0.item.childIds : $0.item.blockedBy } ?? [])
        if ids.contains(where: { !had.contains($0) && plan.circles(id, waitingOn: $0) }) { return nil }
        guard let c = change(id, [field: ids]) else { return nil }
        apply([c])
        return [c]
    }

    private func newTask(_ fields: Doc) -> Doc {
        let base: Doc = [
            "title": "", "description": "", "columnId": "todo", "subteamId": "", "assigneeUids": [String](), "backupUids": [String](), "dueDate": "",
            "startDate": "", "estHours": "", "flagged": false, "dod": "", "priority": "med", "subsystem": "", "checklist": [Doc](),
            "blockedBy": [String](), "childIds": [String](), "isGoal": false, "reminders": [90], "seasonId": currentSeason.id,
            "position": newTaskPosition("todo"), "createdBy": uid, "createdAt": nowMs, "commentCount": 0,
        ]
        return base.merging(fields) { _, new in new }
    }

    /// who: the project manager.
    func addGoal(title: String, due: String, subteamId: String, who: [String]) async throws {
        let data = newTask(["title": title, "dueDate": due, "subteamId": subteamId, "isGoal": true, "priority": "high", "assigneeUids": who])
        if demo { addDemo("demo-\(UUID().uuidString.prefix(8))", data); return }
        try await db.collection("tasks").addDocument(data: data)
    }

    /// The milestone and its place in the goal, together. who: its project manager. dod: when it counts as done.
    func addMilestone(to goalId: String, title: String, subteamId: String, start: String, due: String, waitsOn: String, who: [String], dod: String) async throws {
        let data = newTask(["title": title, "subteamId": subteamId, "startDate": start, "dueDate": due, "blockedBy": waitsOn.isEmpty ? [String]() : [waitsOn], "assigneeUids": who, "dod": dod, "milestone": true])
        let kids = task(goalId)?.childIds ?? []
        if demo {
            let id = "demo-\(UUID().uuidString.prefix(8))"
            addDemo(id, data)
            if let g = task(goalId) { update(g, ["childIds": kids + [id]]) }
            return
        }
        let ref = db.collection("tasks").document()
        let batch = db.batch()
        batch.setData(data, forDocument: ref)
        batch.updateData(["childIds": kids + [ref.documentID]], forDocument: db.document("tasks/\(goalId)"))
        try await batch.commit()
    }

    private func addDemo(_ id: String, _ data: Doc) {
        demoDocs[id] = data
        allTasks.append(TaskItem(id: id, data))
    }
}
