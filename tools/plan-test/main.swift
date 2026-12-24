import Foundation

// Checks SeasonPlan.swift against the website's own answers (plan.expected, the same file as SOR-Android's SeasonPlanTest).
// Run it with tools/plan-test/run.sh. Not part of the app.
// A line is one task: 12 fields that go in, then what the website says about it. "=all", "=mine" and "=cad" lines are the page's
// sections and the things to fix, for everyone, one person and one subteam. A blank line ends a list.

func ids(_ s: String) -> [String] { s.split(separator: ",").map(String.init) }
var checks = 0, wrong = 0
func same(_ at: String, _ want: String, _ got: String) {
    checks += 1
    if want != got { wrong += 1; if wrong <= 10 { print("\(at)\n  website: \(want)\n  app:     \(got)") } }
}
func say(_ n: Int?) -> String { n.map(String.init) ?? "" }

let text = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
for (c, block) in text.components(separatedBy: "\n\n").enumerated() {
    let all = block.components(separatedBy: "\n")
    let lines = all.filter { !$0.hasPrefix("=") }.map { $0.components(separatedBy: "|") }
    let plan = SeasonPlan(lines.map { f in
        SeasonPlan.Item(id: f[0], title: f[0], subteamId: f[1], startDate: f[2], dueDate: f[3], newDueDate: f[4], blockedBy: ids(f[5]), childIds: ids(f[6]),
                        isGoal: f[7] == "1", done: f[8] == "1", active: f[9] == "1", position: Double(f[10]) ?? 0, who: ids(f[11]))
    }, today: 20810)
    for f in lines {
        let at = "list \(c), \(f[0])", r = plan.rows[f[0]]!, s = plan.status(r)
        same(at, f[12...15].joined(separator: "|"), [say(r.start), say(r.due), say(r.orig), r.hasStart ? "1" : "0"].joined(separator: "|"))
        same(at, f[16...20].joined(separator: "|"), [s.kind.rawValue, s.text, s.waitsFor.map { "Waiting for “\($0)”" } ?? "", s.clash?.dep ?? "", say(s.clash?.to)].joined(separator: "|"))
        same("\(at) waiting", f[21], "\(plan.waiting(on: f[0]))")
        guard !r.undated, let due = Int(f[23]) else { continue }
        let start = Int(f[22])
        same("\(at) moved", f[24], plan.datePatch(f[0], start: start, due: due).sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ","))
        if !r.item.isGoal { same("\(at) later", f[25], plan.later(than: f[0], start: start ?? due, due: due).map { "\($0.id):\($0.start):\($0.due)" }.joined(separator: ",")) }
    }
    for p in all where p.hasPrefix("=") {
        let f = p.dropFirst().components(separatedBy: "|")
        let secs = plan.sections(ops: ["biz", "media"], show: f[0], me: "me")
        same("list \(c), \(f[0])", f[1], secs.map { s in "\(s.id)/\(s.goal == nil ? s.title : "")/" + s.lines.map { "\($0.id).\($0.depth)" }.joined(separator: ",") }.joined(separator: ";"))
        same("list \(c), \(f[0]) to fix", f[2], plan.problems(secs).map(\.id).joined(separator: ","))
    }
}
print(wrong == 0 ? "OK: \(checks) checks match the website" : "\(wrong) of \(checks) checks are different from the website")
exit(wrong == 0 ? 0 : 1)
