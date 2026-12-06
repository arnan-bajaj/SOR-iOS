import Foundation
import FirebaseFirestore

/// Leads taking attendance in the app (the website's Take Attendance, students grid and roster).
/// One attendance doc per person per shift; no doc means Not present. Leads write any of them (firestore.rules).
extension AppModel {
    static let partialAfterMin = 25.0
    static let codeHours = 3.0

    /// seasonShifts in mod-shifts: the open season's meetings so far, newest first, without Board meetings and all-day events.
    var takeShifts: [Shift] {
        let today = Day.iso(), from = seasonFrom, to = currentSeason.end
        var ids = events.filter { !$0.allDay && $0.dayKey >= from && $0.dayKey <= min(to, today) }.map(\.id)
        for (id, d) in meetingExtras where d.str("date") >= from && d.str("date") <= min(to, today) && d.str("calendarEventId").isEmpty && !ids.contains(id) { ids.append(id) }
        return ids.compactMap(shift).filter { !$0.isBoardMeeting }.sorted { ($0.date, $0.start) > ($1.date, $1.start) }
    }

    /// Students for the grid: the active roster's students; with no roster yet, every student with an account.
    var attendanceStudents: [Who] {
        let fromRoster = rosterPeople.filter { !["parent", "mentor"].contains($0.kind) }
        if !roster.isEmpty { return fromRoster }
        return users.filter { ["member", "lead", "admin"].contains($0.role.rawValue) && !["parent", "mentor"].contains($0.memberType) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .map { Who(key: $0.id, uid: $0.id, rosterId: "", name: $0.name, kind: "student", femaleAdult: false) }
    }

    /// Parents and mentors, for marking them at a shift. They never reach a student's grid or score.
    var attendanceAdults: [Who] {
        var rows = rosterPeople.filter { ["parent", "mentor"].contains($0.kind) }
        let seen = Set(rows.map(\.uid).filter { !$0.isEmpty })
        for u in users where !seen.contains(u.id) && u.role != .pending && ["parent", "mentor"].contains(u.memberType) && !roster.contains(where: { $0.uid == u.id }) {
            rows.append(Who(key: u.id, uid: u.id, rosterId: "", name: u.name, kind: u.memberType, femaleAdult: false))
        }
        return rows.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func isMark(_ m: Mark, _ sh: Shift, _ w: Who) -> Bool {
        m.meetingId == sh.id && ((!w.uid.isEmpty && m.uid == w.uid) || (!w.rosterId.isEmpty && m.rosterId == w.rosterId))
    }
    func markRecord(_ sh: Shift, _ w: Who) -> Mark? {
        (w.uid.isEmpty ? nil : markIndex.byShift["\(sh.id)|u:\(w.uid)"]) ?? (w.rosterId.isEmpty ? nil : markIndex.byShift["\(sh.id)|r:\(w.rosterId)"])
    }
    func markStatus(_ sh: Shift, _ w: Who) -> MarkStatus? { markRecord(sh, w).flatMap { MarkStatus(rawValue: $0.status) } }

    /// Every mark of one person: under their account and under their roster entry.
    func markList(of w: Who) -> [Mark] {
        let a = w.uid.isEmpty ? [] : markIndex.byPerson["u:\(w.uid)"] ?? []
        let b = w.rosterId.isEmpty ? [] : markIndex.byPerson["r:\(w.rosterId)"] ?? []
        if b.isEmpty { return a }
        if a.isEmpty { return b }
        let ids = Set(a.map(\.id))
        return a + b.filter { !ids.contains($0.id) }
    }

    /// meetingId → status for one person: marks under their account and under their roster entry.
    func marks(of w: Who) -> [String: MarkStatus] {
        var out: [String: MarkStatus] = [:]
        for m in markList(of: w) {
            guard let st = MarkStatus(rawValue: m.status) else { continue }
            if out[m.meetingId] == nil { out[m.meetingId] = st }
        }
        return out
    }

    func signedUp(_ sh: Shift, _ w: Who) -> Bool {
        needSignups(from: sh.date)
        return (signupsByMeeting[sh.id] ?? []).contains { ($0.uid == w.uid && !w.uid.isEmpty) || $0.uid == w.key || (!w.rosterId.isEmpty && $0.rosterId == w.rosterId) }
    }

    /// Mark these people (nil = take the mark away, back to Not present), like setMark and setMarks on the website.
    func setMarks(_ sh: Shift, _ people: [Who], _ status: MarkStatus?) async {
        let batch = db.batch()
        var local: [Mark] = []
        for w in people {
            let id = "\(sh.id)__\(w.key)"
            for old in teamMarks where isMark(old, sh, w) && old.id != id { batch.deleteDocument(db.document("attendance/\(old.id)")) }
            if let status {
                let doc: Doc = [
                    "meetingId": sh.id, "seasonId": currentSeason.id, "date": sh.date, "title": sh.title, "online": sh.online,
                    "uid": w.uid, "rosterId": w.rosterId, "name": w.name, "kind": w.kind, "status": status.rawValue,
                    "source": "lead", "at": nowMs, "by": uid,
                ]
                batch.setData(doc, forDocument: db.document("attendance/\(id)"))
                local.append(Mark(id: id, doc))
            } else {
                batch.deleteDocument(db.document("attendance/\(id)"))
            }
        }
        if demo {
            for w in people { teamMarks.removeAll { isMark($0, sh, w) } }
            teamMarks.append(contentsOf: local)
            return
        }
        do { try await batch.commit() } catch { toast = Self.friendly(error) }
    }

    // MARK: Check-in codes (startCheckIn)

    func checkInCode(for sh: Shift) async -> (code: String, until: Double)? {
        guard let d = try? await db.document("attendanceCodes/\(sh.id)").getDocument().data(), d.num("expiresAt") > Date().timeIntervalSince1970 * 1000 else { return nil }
        return (d.str("code"), d.num("expiresAt"))
    }

    func startCheckIn(_ sh: Shift) async -> (code: String, until: Double)? {
        let code = String(Int.random(in: 1000...9999))
        let until = max(Date().timeIntervalSince1970 * 1000 + Self.codeHours * 3600_000, sh.end)
        if demo { return (code, until) }
        do {
            try await db.document("attendanceCodes/\(sh.id)").setData([
                "code": code, "expiresAt": until, "onTimeUntil": sh.start + Self.partialAfterMin * 60_000, "by": uid,
            ])
            return (code, until)
        } catch { toast = Self.friendly(error); return nil }
    }

    /// The shift's own settings (counted, online, multiplier), merged into meetings/{id} like patchShift.
    func patchShift(_ sh: Shift, _ patch: Doc) async {
        if demo { return }
        do {
            let ref = db.document("meetings/\(sh.id)")
            if meetingExtras[sh.id] != nil { try await ref.updateData(patch) }
            else {
                var data: Doc = ["title": sh.title, "date": sh.date, "notes": "", "calendarEventId": sh.id, "createdBy": uid, "createdAt": nowMs]
                data.merge(patch) { $1 }
                try await ref.setData(data)
            }
        } catch { toast = Self.friendly(error) }
    }

    // MARK: Roster (leads keep it)

    func saveRoster(_ r: RosterPerson?, name: String, kind: String, uid linked: String, female: Bool, active: Bool) async {
        let data: Doc = ["name": name.trimmingCharacters(in: .whitespaces), "kind": kind, "uid": linked, "female": female, "active": active]
        if demo { return }
        do {
            if let r { try await db.document("roster/\(r.id)").updateData(data) }
            else { var d = data; d["aliases"] = [String](); d["parentIds"] = [String](); try await db.collection("roster").addDocument(data: d) }
            toast = r == nil ? "Added \(name)" : "Saved \(name)"
        } catch { toast = Self.friendly(error) }
    }
}

/// teamMarks by "meetingId|u:uid" / "meetingId|r:rosterId" (the first one wins, like teamMarks.first) and by person.
struct MarkIndex {
    var byShift: [String: Mark] = [:]
    var byPerson: [String: [Mark]] = [:]
    init(_ marks: [Mark]) {
        for m in marks {
            if !m.uid.isEmpty {
                let k = "\(m.meetingId)|u:\(m.uid)"; if byShift[k] == nil { byShift[k] = m }
                byPerson["u:\(m.uid)", default: []].append(m)
            }
            if !m.rosterId.isEmpty {
                let k = "\(m.meetingId)|r:\(m.rosterId)"; if byShift[k] == nil { byShift[k] = m }
                byPerson["r:\(m.rosterId)", default: []].append(m)
            }
        }
    }
}
