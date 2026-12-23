import FirebaseFirestore
import Foundation

/// The Timeline's plan and the changes people make to it. Every write is the website's (`mod-timeline` in index.html).
extension AppModel {
    /// This season's tasks as a plan: what's due when, and what's running late because of something else.
    var seasonPlan: SeasonPlan {
        SeasonPlan(tasks.map {
            .init(id: $0.id, title: $0.title, subteamId: $0.subteamId, startDate: $0.startDate, dueDate: $0.dueDate, newDueDate: $0.newDueDate,
                  blockedBy: $0.blockedBy, childIds: $0.childIds, isGoal: $0.isGoal, done: isDone($0))
        }, today: SeasonPlan.day(Day.iso())!)
    }

    /// Business and Outreach, the subteams the Operations VP covers: on the Schedule only inside a goal with technical steps.
    var opsSubteams: Set<String> {
        let ids = settings["leadership"]?.docs("positions").first { $0.str("id") == "ovp" }?.strs("subteamIds") ?? []
        return Set(ids.isEmpty ? ["biz", "media"] : ids)
    }

    /// One change to one task, and what it was before.
    struct TaskChange { let id: String, patch: Doc, before: Doc }

    private func change(_ id: String, _ patch: Doc) -> TaskChange? {
        guard let t = task(id) else { return nil }
        let was: Doc = ["dueDate": t.dueDate, "newDueDate": t.newDueDate, "startDate": t.startDate, "blockedBy": t.blockedBy, "childIds": t.childIds]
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

    /// New days for a task. Returns the change (for Undo) and how many later tasks it now holds up that it didn't before.
    func setDays(_ id: String, start: Int?, due: Int) -> (changes: [TaskChange], held: Int)? {
        let plan = seasonPlan
        guard let c = change(id, plan.datePatch(id, start: start, due: due)) else { return nil }
        let was = Set(plan.held(behind: id).map(\.item.id))
        apply([c])
        // The database's own copy can be a moment behind, so work the new plan out from the change itself
        let held = planned(with: [c]).held(behind: id)
        return ([c], held.contains { !was.contains($0.item.id) } ? held.count : 0)
    }

    /// Moves everything this task holds up to the days it can really happen.
    func moveHeld(behind id: String, after changes: [TaskChange]) -> [TaskChange] {
        let plan = planned(with: changes)
        let moves = plan.held(behind: id).compactMap { r in change(r.item.id, plan.datePatch(r.item.id, start: r.item.isGoal ? nil : r.from, due: r.finish)) }
        apply(moves)
        return moves
    }

    private func planned(with changes: [TaskChange]) -> SeasonPlan {
        let p = seasonPlan
        return SeasonPlan(p.order.map { id in
            var i = p.rows[id]!.item
            for c in changes where c.id == id {
                if let v = c.patch["dueDate"] as? String { i.dueDate = v }
                if let v = c.patch["newDueDate"] as? String { i.newDueDate = v }
                if let v = c.patch["startDate"] as? String { i.startDate = v }
            }
            return i
        }, today: p.today)
    }

    /// What it waits on, or a goal's steps. Nil if that would go in a circle.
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

    func addGoal(title: String, due: String, subteamId: String) async throws {
        let data = newTask(["title": title, "dueDate": due, "subteamId": subteamId, "isGoal": true, "priority": "high"])
        if demo { addDemo("demo-\(UUID().uuidString.prefix(8))", data); return }
        try await db.collection("tasks").addDocument(data: data)
    }

    /// The step and its place in the goal, together.
    func addStep(to goalId: String, title: String, subteamId: String, start: String, due: String, waitsOn: String, who: [String]) async throws {
        let data = newTask(["title": title, "subteamId": subteamId, "startDate": start, "dueDate": due, "blockedBy": waitsOn.isEmpty ? [String]() : [waitsOn], "assigneeUids": who])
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
