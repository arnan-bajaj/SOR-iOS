import Foundation
import SwiftUI
import FirebaseFirestore

// Your season, wrapped, and the badges you collect: a native port of mod-wrapped in index.html (2026-12-03).
// One Wrapped for every offseason and every build season. The numbers, badges and levels must match the website's
// gather() and BADGES, so the same person sees the same thing in both places. It only reads. Confidential action
// items never count here, since people screenshot these.

/// What one season adds up to for you (gather() in mod-wrapped).
struct WrappedStats {
    struct Named { var name: String; var n: Int }
    struct SubteamCount { var name: String; var color: Color; var n: Int }

    var season: Season
    var name: String
    var hasMarks = true

    var score = Score()
    var came = 0, inPerson = 0, online = 0, hours = 0
    var day: Named?
    var streak = 0
    var month: Named?
    var first = ""
    var onTime = 0, weekends = 0, lateNights = 0, days = 1
    var held = 0
    var dayOne: Int?
    var bigDays = 0, longest = 0, doubles = 0, everywhere = 0, perfectMonths = 0, showUps = 0, rate = 0
    var topPct = 0, place = 0
    var timesAvg = 0.0
    var tasksDone = 0, tasksStarted = 0, goals = 0, teamDone = 0, sweep = 0, goalsDone = 0, subteamsDone = 0
    var subteam: SubteamCount?
    var items = 0, itemsDone = 0
    var signups = 0
    var firstSignup = ""

    var firstName: String { name.split(separator: " ").first.map(String.init) ?? "you" }
}

// MARK: - Badges

/// Every badge there is, each with bronze, silver and gold (BADGES in mod-wrapped). `levels` are the thresholds;
/// `low` means smaller is better. Never one that reads as a knock.
struct Badge: Identifiable {
    let id: String
    let symbol: String
    let name: String
    let levels: [Int]
    var low = false
    let value: (WrappedStats) -> Int?
    let need: (Int) -> String
    let says: (WrappedStats) -> String

    static let levelNames = ["", "Bronze", "Silver", "Gold"]

    /// levelOf in mod-wrapped: 0 not yet, 1 bronze, 2 silver, 3 gold.
    func level(_ d: WrappedStats?) -> Int {
        guard let d, let v = value(d) else { return 0 }
        if !low && !(v > 0) && levels[0] > 0 { return 0 }
        return levels.enumerated().reduce(0) { lv, e in (low ? v <= e.element : v >= e.element) ? e.offset + 1 : lv }
    }

    static func plural(_ n: Int, _ one: String, _ many: String? = nil) -> String { n == 1 ? one : (many ?? one + "s") }

    static let all: [Badge] = [
        Badge(id: "top", symbol: "trophy.fill", name: "Top of the team", levels: [50, 25, 10], low: true,
              value: { $0.topPct > 0 ? $0.topPct : nil }, need: { "Finish in the top \($0)% of students for shifts" }, says: { "Top \($0.topPct)% for shifts" }),
        Badge(id: "there", symbol: "hand.raised.fill", name: "Always there", levels: [70, 85, 95],
              value: { $0.came >= 5 ? $0.rate : 0 }, need: { "Make it to \($0)% of meetings (at least 5)" }, says: { "At \($0.rate)% of meetings" }),
        Badge(id: "streak", symbol: "flag.fill", name: "Iron streak", levels: [4, 8, 12],
              value: { $0.streak }, need: { "Come to a meeting \($0) weeks in a row" }, says: { "\($0.streak) weeks in a row" }),
        Badge(id: "showup", symbol: "person.3.fill", name: "Showing up", levels: [1, 10, 30],
              value: { $0.came }, need: { $0 == 1 ? "Come to your first meeting" : "Come to \($0) meetings in a season" }, says: { "\($0.came) \(plural($0.came, "meeting"))" }),
        Badge(id: "dayone", symbol: "sparkles", name: "Day one", levels: [14, 7, 0], low: true,
              value: { $0.dayOne }, need: { $0 == 0 ? "Be at the season's very first meeting" : "Come to a meeting in the season's first \($0 == 7 ? "week" : "2 weeks")" },
              says: { $0.dayOne == 0 ? "At the very first meeting" : "In by day \($0.dayOne ?? 0)" }),
        Badge(id: "hangar", symbol: "wrench.and.screwdriver.fill", name: "Hangar regular", levels: [24, 60, 120],
              value: { $0.hours }, need: { "Put in \($0) hours at meetings" }, says: { "\($0.hours) hours on the robot" }),
        Badge(id: "ontime", symbol: "clock.fill", name: "Never late", levels: [80, 90, 100],
              value: { $0.came >= 5 ? $0.onTime : 0 }, need: { $0 == 100 ? "Be there at the start every time (at least 5)" : "Be there at the start \($0)% of the time (at least 5)" },
              says: { "\($0.onTime)% right on time" }),
        Badge(id: "perfect", symbol: "calendar", name: "Perfect month", levels: [1, 2, 4],
              value: { $0.perfectMonths }, need: { $0 == 1 ? "Make every meeting in a month (3 or more held)" : "Have \($0) perfect months in a season" },
              says: { "\($0.perfectMonths) perfect \(plural($0.perfectMonths, "month"))" }),
        Badge(id: "weekend", symbol: "sun.max.fill", name: "Weekend warrior", levels: [3, 6, 10],
              value: { $0.weekends }, need: { "Come to \($0) weekend meetings" }, says: { "\($0.weekends) weekend meetings" }),
        Badge(id: "night", symbol: "moon.stars.fill", name: "Night shift", levels: [5, 10, 20],
              value: { $0.lateNights }, need: { "Be at \($0) meetings that run till 8:30 or later" }, says: { "\($0.lateNights) meetings that ran late" }),
        Badge(id: "marathon", symbol: "hourglass", name: "Marathon", levels: [4, 6, 8],
              value: { $0.longest }, need: { "Be at a meeting that runs \($0) hours or more" }, says: { "A \($0.longest)-hour meeting" }),
        Badge(id: "double", symbol: "square.on.square.fill", name: "Double shift", levels: [1, 3, 6],
              value: { $0.doubles }, need: { $0 == 1 ? "Come to two meetings on the same day" : "Pull a double shift \($0) times" },
              says: { "\($0.doubles) double \(plural($0.doubles, "day"))" }),
        Badge(id: "bigday", symbol: "scope", name: "Big day", levels: [1, 3, 5],
              value: { $0.bigDays }, need: { $0 == 1 ? "Be at a competition, scrimmage or extra-weight shift" : "Be at \($0) competitions, scrimmages or extra-weight shifts" },
              says: { "\($0.bigDays) big \(plural($0.bigDays, "day"))" }),
        Badge(id: "everywhere", symbol: "globe.americas.fill", name: "Everywhere", levels: [2, 4, 8],
              value: { $0.everywhere }, need: { "Come to \($0) meetings online and \($0) in person" }, says: { "\($0.inPerson) in person, \($0.online) online" }),
        Badge(id: "closer", symbol: "checkmark.square.fill", name: "The closer", levels: [5, 15, 30],
              value: { $0.tasksDone }, need: { "Finish \($0) tasks in a season" }, says: { "\($0.tasksDone) tasks done" }),
        Badge(id: "sweep", symbol: "checkmark.seal.fill", name: "Clean sweep", levels: [70, 85, 100],
              value: { $0.sweep }, need: { $0 == 100 ? "Finish every task you're on (at least 3)" : "Finish \($0)% of the tasks you're on (at least 3)" },
              says: { "\($0.sweep)% of your tasks done" }),
        Badge(id: "ideas", symbol: "lightbulb.fill", name: "Idea machine", levels: [10, 25, 50],
              value: { $0.tasksStarted }, need: { "Put \($0) tasks on a board" }, says: { "\($0.tasksStarted) tasks put on a board" }),
        Badge(id: "allround", symbol: "square.grid.2x2.fill", name: "All-rounder", levels: [2, 3, 5],
              value: { $0.subteamsDone }, need: { "Finish tasks for \($0) different subteams" }, says: { "Tasks done for \($0.subteamsDone) subteams" }),
        Badge(id: "goals", symbol: "pin.fill", name: "Goal getter", levels: [1, 2, 4],
              value: { $0.goalsDone }, need: { $0 == 1 ? "Be on a team goal that gets done" : "Be on \($0) team goals that get done" },
              says: { "\($0.goalsDone) team \(plural($0.goalsDone, "goal")) done" }),
        Badge(id: "items", symbol: "list.bullet.clipboard.fill", name: "Gets it done", levels: [3, 8, 15],
              value: { $0.itemsDone }, need: { "Close \($0) action items from meetings" }, says: { "\($0.itemsDone) action items closed" }),
        Badge(id: "planner", symbol: "calendar.badge.plus", name: "Planner", levels: [8, 15, 25],
              value: { $0.signups }, need: { "Sign up for \($0) meetings" }, says: { "\($0.signups) meetings signed up for" }),
    ]
}

/// A badge one season earned (badgesOf in mod-wrapped).
struct EarnedBadge: Identifiable {
    let badge: Badge
    let level: Int
    let stats: WrappedStats
    var id: String { badge.id }
    var says: String { badge.says(stats) }
}

extension WrappedStats {
    /// The badges this season earned, gold first.
    var badges: [EarnedBadge] {
        Badge.all.map { EarnedBadge(badge: $0, level: $0.level(self), stats: self) }.filter { $0.level > 0 }.sorted { $0.level > $1.level }
    }
}

/// One badge across every season: your best level, and every season that earned it (for the collection and the card).
struct BadgeProgress: Identifiable {
    let badge: Badge
    let by: [EarnedBadge] // best first
    var id: String { badge.id }
    var best: EarnedBadge? { by.first }
    var level: Int { best?.level ?? 0 }
    /// What the next level takes, or that it's maxed out.
    var next: String {
        switch level {
        case 0: "Bronze: \(badge.need(badge.levels[0]))"
        case 3: "Maxed out. Gold."
        default: "\(Badge.levelNames[level + 1]): \(badge.need(badge.levels[level]))"
        }
    }
}

// MARK: - Reading a season

/// Each season's numbers, remembered for this visit. The open season's are read again after 5 minutes.
@MainActor final class WrappedCache {
    static let shared = WrappedCache()
    var stats: [String: (at: Date, value: WrappedStats)] = [:]
    /// Today's copy of the team's attendance
    var team: (day: String, uid: String, value: TeamAttendance)?
}

/// The team's attendance, roster and your signups, from seasonCache/attendance: one document the server makes once a day
/// (site-server/lib/season-cache.mjs), so Wrapped and Badges cost one read instead of the whole attendance collection.
struct TeamAttendance {
    var marks: [Mark] = []
    var roster: [RosterPerson] = []
    var signups: [Signup] = []

    init?(json: String, uid: String) {
        guard let d = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? Doc,
              let meetings = d["meetings"] as? [[Any]], let people = d["people"] as? [[String]], let statuses = d["statuses"] as? [String],
              let packed = d["marks"] as? [[Int]] else { return nil }
        let meeting: (Int) -> Doc = { i in
            let m = meetings[i]
            return ["meetingId": m[0], "date": m[1], "title": m[2], "online": (m[3] as? Int) == 1]
        }
        marks = packed.enumerated().map { i, m in
            var doc = meeting(m[0])
            doc["uid"] = people[m[1]][0]; doc["rosterId"] = people[m[1]][1]; doc["status"] = statuses[m[2]]
            return Mark(id: "\(i)", doc)
        }
        roster = d.docs("roster").map { RosterPerson(id: $0.str("id"), $0) }
        signups = ((d["signups"] as? Doc)?[uid] as? [Int] ?? []).map { i in
            var doc = meeting(i)
            doc["uid"] = uid
            return Signup(id: "\(i)", doc)
        }
    }
}

extension AppModel {
    /// seasonFrom in mod-state for any season: the team's switch day if it opened this one early.
    func seasonFrom(_ s: Season) -> String {
        if let team = settings["season"], team.str("activeId") == s.id, !team.str("since").isEmpty, team.str("since") < s.start { return team.str("since") }
        return s.start
    }
    /// seasonForDay in mod-state.
    func seasonForDay(_ day: String) -> Season? {
        let list = seasons
        if let team = settings["season"], let on = list.first(where: { $0.id == team.str("activeId") }),
           day >= team.str("since"), day <= on.end || day <= Day.iso() { return on }
        return list.first { $0.start <= day && day <= $0.end }
    }
    /// Every season that has begun, newest first. Each offseason and each build season is its own season.
    var begunSeasons: [Season] { seasons.filter { seasonFrom($0) <= Day.iso() }.reversed() }
    /// The ones whose Wrapped is out (AppModel+WrappedRelease).
    var wrappedSeasons: [Season] { begunSeasons.filter { wrappedRelease($0) != nil } }
    /// Its numbers still change, so they're read again now and then.
    func isStillGoing(_ s: Season) -> Bool { s.id == currentSeason.id || s.end >= Day.iso() }

    func wrapped(_ season: Season) async throws -> WrappedStats {
        if let hit = WrappedCache.shared.stats[season.id], !(isStillGoing(season) && Date().timeIntervalSince(hit.at) > 300) { return hit.value }
        let d = try await gatherWrapped(season)
        WrappedCache.shared.stats[season.id] = (Date(), d)
        return d
    }

    private func teamAttendance() async -> TeamAttendance? {
        if let hit = WrappedCache.shared.team, hit.day == Day.iso(), hit.uid == uid { return hit.value }
        let me = uid
        guard let json = try? await db.document("seasonCache/attendance").getDocument().data()?.str("json"),
              let value = TeamAttendance(json: json, uid: me) else { return nil }
        WrappedCache.shared.team = (Day.iso(), me, value)
        return value
    }

    /// gather() in mod-wrapped.
    private func gatherWrapped(_ season: Season) async throws -> WrappedStats {
        let me = uid
        let inIt: (String) -> Bool = { [self] day in !day.isEmpty && seasonForDay(day)?.id == season.id }
        let from = seasonFrom(season)

        // The season's marks for everyone (for "held" and where you stand), the roster, and your signups
        var marks: [Mark]?
        var people = roster
        var mySignups: [Signup] = []
        if demo {
            marks = teamMarks
            mySignups = signups.filter { $0.uid == me }
        } else {
            let team = await teamAttendance()
            marks = team?.marks ?? (myMarks.isEmpty ? nil : myMarks) // not made yet: just your own
            if let team { people = team.roster }
            mySignups = team?.signups ?? signups.filter { $0.uid == me }
        }
        let name = profile?.name ?? authName
        let mine = people.first { $0.uid == me } ?? people.first { r in r.uid.isEmpty && ([r.name] + r.aliases).contains { Self.normName($0) == Self.normName(name) && !Self.normName(name).isEmpty } }
        let isMe: (Mark) -> Bool = { $0.uid == me || (mine != nil && $0.rosterId == mine!.id) }
        var out = WrappedStats(season: season, name: name)
        out.hasMarks = marks != nil

        // ── Shifts, the way the sheet scores them
        let all = (marks ?? []).filter { inIt($0.date) }
        var shifts: [String: Shift] = [:]
        for a in all where shifts[a.meetingId] == nil { shifts[a.meetingId] = shift(a.meetingId) ?? Self.shiftFromMark(a) }
        shifts = shifts.filter { !$0.value.isBoardMeeting }
        let list = Array(shifts.values)
        var myStatus: [String: String] = [:]
        for a in all where isMe(a) && shifts[a.meetingId] != nil { myStatus[a.meetingId] = a.status }
        out.score = Self.scoreOf(myStatus, list)
        let cameShifts = list.filter { $0.counted && ["present", "partial"].contains(myStatus[$0.id] ?? "") }.sorted { $0.date < $1.date }
        out.came = cameShifts.count
        out.inPerson = cameShifts.filter { !$0.online }.count
        out.online = out.came - out.inPerson
        let hrs = cameShifts.reduce(0.0) { h, sh in
            h + (sh.end > sh.start ? (sh.end - sh.start) / 3_600_000 * (MarkStatus(rawValue: myStatus[sh.id] ?? "")?.value ?? 0) : 0)
        }
        out.hours = Int(hrs.rounded())

        // ── Your usual day, longest run of weeks, busiest month
        let cal = Calendar.current
        let weekday: (String) -> Int = { (Day.date($0).map { cal.component(.weekday, from: $0) } ?? 1) - 1 }
        var byDay = [Int](repeating: 0, count: 7)
        cameShifts.forEach { byDay[weekday($0.date)] += 1 }
        let topDay = byDay.firstIndex(of: byDay.max() ?? 0) ?? 0
        let weekdays = ["Sundays", "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays"]
        out.day = cameShifts.count >= 3 ? .init(name: weekdays[topDay], n: byDay[topDay]) : nil
        let weeks = Set(cameShifts.compactMap { Day.date($0.date) }.map { d in cal.date(byAdding: .day, value: -((cal.component(.weekday, from: d) + 5) % 7), to: d)! }).sorted()
        var run = 0, best = 0
        var prev: Date?
        for w in weeks {
            run = prev.map { Int((w.timeIntervalSince($0) / 86400).rounded()) == 7 } == true ? run + 1 : 1
            best = max(best, run)
            prev = w
        }
        out.streak = best
        var months: [String: Int] = [:]
        cameShifts.forEach { months[String($0.date.prefix(7)), default: 0] += 1 }
        if let (busy, n) = months.sorted(by: { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }).first, n > 1, let d = Day.date("\(busy)-15") {
            out.month = .init(name: d.formatted(.dateTime.month(.wide)), n: n)
        }
        out.first = cameShifts.first?.date ?? ""
        let present = cameShifts.filter { myStatus[$0.id] == "present" }.count
        out.onTime = out.came > 0 ? Int((Double(present) / Double(out.came) * 100).rounded()) : 0
        out.weekends = cameShifts.filter { [0, 6].contains(weekday($0.date)) }.count
        out.lateNights = cameShifts.filter { sh in
            guard sh.end > 0 else { return false }
            let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: sh.end / 1000))
            return (c.hour ?? 0) * 60 + (c.minute ?? 0) >= 20 * 60 + 30
        }.count
        let endOfSeason = (Day.date(season.end) ?? Date()).addingTimeInterval(86399)
        out.days = max(1, Int((min(Date(), endOfSeason).timeIntervalSince(Day.date(from) ?? Date()) / 86400).rounded()))

        // ── The team, and where you stand among the students (only said when it's something to be proud of)
        let held = list.filter { sh in sh.counted && all.contains { $0.meetingId == sh.id && ["present", "partial"].contains($0.status) } }
        out.held = held.count
        let cameIds = Set(cameShifts.map(\.id))
        let heldByDate = held.sorted { ($0.date, $0.start) < ($1.date, $1.start) }
        if let firstCame = cameShifts.first {
            out.dayOne = heldByDate.first.map { cameIds.contains($0.id) } == true ? 0
                : Int(((Day.date(firstCame.date) ?? Date()).timeIntervalSince(Day.date(from) ?? Date()) / 86400).rounded())
        }
        out.bigDays = cameShifts.filter { $0.weight > 1 || CalEvent.isCompetition($0.title) || $0.title.range(of: "scrimmage", options: .caseInsensitive) != nil }.count
        out.longest = Int(cameShifts.map { $0.end > $0.start ? ($0.end - $0.start) / 3_600_000 : 0 }.max() ?? 0)
        var perDay: [String: Int] = [:]
        cameShifts.forEach { perDay[$0.date, default: 0] += 1 }
        out.doubles = perDay.values.filter { $0 >= 2 }.count
        out.everywhere = min(out.inPerson, out.online)
        var heldMonths: [String: [Shift]] = [:]
        held.forEach { heldMonths[String($0.date.prefix(7)), default: []].append($0) }
        out.perfectMonths = heldMonths.values.filter { m in m.count >= 3 && m.allSatisfy { cameIds.contains($0.id) } }.count
        out.showUps = all.filter { shifts[$0.meetingId]?.counted == true && ["present", "partial"].contains($0.status) }.count
        out.rate = held.isEmpty ? 0 : Int((Double(out.came) / Double(held.count) * 100).rounded())
        let kindOf = Dictionary(people.map { ($0.id, $0.kind) }, uniquingKeysWith: { a, _ in a })
        var others: [String: [String: String]] = [:]
        for a in all where !isMe(a) && shifts[a.meetingId] != nil {
            let key = a.rosterId.isEmpty ? "u:\(a.uid)" : "r:\(a.rosterId)"
            let kind = !a.rosterId.isEmpty ? kindOf[a.rosterId] : (["parent", "mentor"].contains(person(a.uid)?.memberType ?? "") ? "adult" : "student")
            guard kind == "student" else { continue }
            others[key, default: [:]][a.meetingId] = a.status
        }
        let amStudent = !["parent", "mentor"].contains(profile?.memberType ?? "") && (mine == nil || mine?.kind == "student")
        if amStudent && out.score.score > 0 && others.count >= 4 {
            let scores = others.values.map { Self.scoreOf($0, list).score }
            let above = scores.filter { $0 > out.score.score }.count
            let pct = max(1, Int((Double(above + 1) / Double(others.count + 1) * 100).rounded(.up)))
            out.topPct = pct <= 50 ? pct : 0
            out.place = above + 1
            let avg = scores.reduce(0, +) / Double(scores.count)
            out.timesAvg = avg > 0 && out.score.score >= avg * 1.2 ? (out.score.score / avg * 10).rounded() / 10 : 0
        }

        // ── Tasks and action items
        let tasks = allTasks.filter { $0.seasonId == season.id }
        let done = tasks.filter { !$0.isGoal && isDone($0) && $0.assigneeUids.contains(me) }
        out.tasksDone = done.count
        out.tasksStarted = tasks.filter { !$0.isGoal && $0.createdBy == me }.count
        out.goals = tasks.filter { $0.isGoal && $0.assigneeUids.contains(me) }.count
        out.teamDone = tasks.filter { !$0.isGoal && isDone($0) }.count
        let assigned = tasks.filter { !$0.isGoal && $0.assigneeUids.contains(me) }
        out.sweep = assigned.count >= 3 ? Int((Double(done.count) / Double(assigned.count) * 100).rounded()) : 0
        out.goalsDone = tasks.filter { $0.isGoal && isDone($0) && $0.assigneeUids.contains(me) }.count
        out.subteamsDone = Set(done.map(\.subteamId)).count
        var subs: [String: Int] = [:]
        done.forEach { subs[$0.subteamId, default: 0] += 1 }
        if let (sid, n) = subs.max(by: { $0.value < $1.value }), let st = subteam(sid) { out.subteam = .init(name: st.name, color: st.color, n: n) }
        let items = actionItems.filter { $0.seasonId == season.id && $0.ownerUids.contains(me) }
        out.items = items.count
        out.itemsDone = items.filter(\.done).count

        // ── Signups
        let signed = mySignups.map { (s: $0, date: $0.date.isEmpty ? shift($0.meetingId)?.date ?? "" : $0.date) }
            .filter { inIt($0.date) }.sorted { $0.date < $1.date }
        out.signups = Set(signed.map(\.s.meetingId)).count
        out.firstSignup = signed.first?.date ?? ""
        return out
    }

    static func normName(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    /// Marks outlive the calendar's window, so a shift can come from its mark alone (as in mod-shifts).
    static func shiftFromMark(_ a: Mark) -> Shift {
        Shift(id: a.meetingId, event: nil, title: a.title.isEmpty ? "Meeting" : a.title, date: a.date, start: 0, end: 0, place: "",
              online: a.online, allDay: false, cancelled: false, counted: true, weight: 1)
    }

    /// scoreOf in mod-shifts, for one person's statuses by meeting id.
    static func scoreOf(_ marks: [String: String], _ shifts: [Shift]) -> Score {
        var out = Score()
        var online = 0.0, complete = 0.0
        for sh in shifts {
            guard let raw = marks[sh.id], let st = MarkStatus(rawValue: raw) else { continue }
            if st == .excused { out.excused += 1 }
            if st == .unexcused { out.unexcused += 1 }
            guard sh.counted else { continue }
            out.counted += 1
            if st == .partial { out.partial += 1 }
            if st == .unproductive { out.unproductive += 1 }
            if st == .present { out.present += 1 }
            let worth = st.value * sh.weight
            if sh.online { online += worth } else { complete += worth }
        }
        out.score = (((online / 3) + complete) * 100).rounded(.towardZero) / 100
        return out
    }
}
