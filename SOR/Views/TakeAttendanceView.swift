import SwiftUI

private extension MarkStatus {
    var short: String {
        switch self {
        case .present: "✓"
        case .partial: "½"
        case .unproductive: "U"
        case .excused: "E"
        case .unexcused: "X"
        }
    }
}

/// Take attendance, the students grid and the roster: the website's Attendance tools for leads, in the app.
struct TakeAttendanceView: View {
    enum Tab: String, CaseIterable, Identifiable { case take = "Take", grid = "Students", roster = "Roster"; var id: String { rawValue } }
    @Environment(AppModel.self) private var model
    @State private var tab: Tab = .take
    @State private var editing: RosterPerson?
    @State private var adding = false

    var body: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $tab) { ForEach(Tab.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).padding(.horizontal, 16).padding(.bottom, 8)
            switch tab {
            case .take: TakePage()
            case .grid: StudentsGridPage()
            case .roster: RosterPage(editing: $editing)
            }
        }
        .appBackground()
        .navigationTitle("Attendance")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if tab == .roster { ToolbarItem(placement: .primaryAction) { Button { adding = true } label: { Image(systemName: "plus") } } }
        }
        .sheet(isPresented: $adding) { RosterForm(person: nil) }
        .sheet(item: $editing) { RosterForm(person: $0) }
        .onAppear { model.wantTeamAttendance(); model.wantRoster() }
    }
}

// MARK: - Take

/// One meeting at a time: the meeting picker at the top switches it (newest first; it opens on the one on now, or the
/// last one). Everything above the list sits on the same 16-point edges as the list's rows.
private struct TakePage: View {
    enum Filter: String, CaseIterable, Identifiable { case all = "All", left = "Not marked", here = "Here", away = "Absent"; var id: String { rawValue } }
    @Environment(AppModel.self) private var model
    @State private var filter: Filter = .all
    @State private var query = ""
    @State private var picked: String?

    private func keep(_ st: MarkStatus?) -> Bool {
        switch filter {
        case .all: true
        case .left: st == nil
        case .here: st == .present || st == .partial || st == .unproductive
        case .away: st == .excused || st == .unexcused
        }
    }

    var body: some View {
        let shifts = model.takeShifts
        let now = Date().timeIntervalSince1970 * 1000
        let current = shifts.first { $0.id == picked } ?? shifts.first { $0.start <= now } ?? shifts.first
        let students = model.attendanceStudents
        VStack(spacing: 10) {
            VStack(spacing: 10) {
                if let current { meetingBar(shifts, current, students) }
                Picker("Filter", selection: $filter) { ForEach(Filter.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented)
            }
            .padding(.horizontal, 16)
            List {
                if !model.loaded.contains("teamAttendance") && !model.demo { SkeletonRows(count: 4).listRowBackground(Color.clear) }
                else if let current {
                    ShiftBody(shift: current, students: students, filter: filter, query: query, keep: keep).id(current.id)
                } else {
                    Text("No meetings yet in \(model.currentSeason.name).").foregroundStyle(.secondary).listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .contentMargins(.horizontal, 16, for: .scrollContent)  // the groups line up with the controls above
            .contentMargins(.top, 4, for: .scrollContent)
            .listSectionSpacing(14)
        }
        .searchable(text: $query, prompt: "Find a student, parent or mentor")
    }

    /// The meeting being taken, with arrows to step to the one before or after, and a menu of every meeting this season.
    private func meetingBar(_ shifts: [Shift], _ sh: Shift, _ students: [AppModel.Who]) -> some View {
        let i = shifts.firstIndex { $0.id == sh.id } ?? 0
        var here = 0, away = 0
        for w in students {
            switch model.markStatus(sh, w) {
            case .present, .partial, .unproductive: here += 1
            case .excused, .unexcused: away += 1
            case nil: break
            }
        }
        let detail = ([Day.date(sh.date)?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? sh.date,
                       sh.cancelled ? "Canceled" : !sh.counted ? "Not counted" : "", sh.online ? "Online: a third" : "", sh.weight > 1 ? "×\(Int(sh.weight))" : "",
                       here + away == 0 ? "Not taken" : "\(here) here" + (away > 0 ? " · \(away) absent" : "")]
            .filter { !$0.isEmpty }).joined(separator: " · ")
        return HStack(spacing: 6) {
            Button { picked = shifts[i + 1].id } label: { Image(systemName: "chevron.left").frame(width: 36, height: 52) }
                .disabled(i + 1 >= shifts.count).accessibilityLabel("Meeting before")
            Menu {
                Picker("Meeting", selection: Binding(get: { sh.id }, set: { picked = $0 })) {
                    ForEach(shifts) { m in
                        Text("\(m.title) · \(Day.date(m.date)?.formatted(.dateTime.month(.abbreviated).day()) ?? m.date)").tag(m.id)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sh.title).font(.headline).foregroundStyle(.primary).lineLimit(1)
                        Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).frame(maxWidth: .infinity).frame(height: 52)
                .background(Color.row, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .tint(.primary)
            .accessibilityLabel("Meeting: \(sh.title), \(detail)")
            Button { picked = shifts[i - 1].id } label: { Image(systemName: "chevron.right").frame(width: 36, height: 52) }
                .disabled(i == 0).accessibilityLabel("Meeting after")
        }
        .font(.body.weight(.semibold))
    }
}

private struct ShiftBody: View {
    @Environment(AppModel.self) private var model
    let shift: Shift
    let students: [AppModel.Who]
    let filter: TakePage.Filter
    let query: String
    let keep: (MarkStatus?) -> Bool
    @State private var checkIn: (code: String, until: Double)?

    var body: some View {
        if shift.date == Day.iso(), !shift.online, shift.start > 0, shift.start - 30 * 60_000 <= Date().timeIntervalSince1970 * 1000 {
            Section { codeRow }.listRowBackground(Color.row)
        }
        let q = query.trimmingCharacters(in: .whitespaces)
        let shown = students.filter { w in keep(model.markStatus(shift, w)) && (q.isEmpty || w.name.localizedCaseInsensitiveContains(q)) }
        let up = shown.filter { model.signedUp(shift, $0) }
        let upKeys = Set(up.map(\.key))
        let waiting = students.filter { model.signedUp(shift, $0) && model.markStatus(shift, $0) == nil }
        Section("Students") {
            if shown.isEmpty { Text(students.isEmpty ? "No students on the roster yet." : "No one here.").foregroundStyle(.secondary) }
            if !waiting.isEmpty {
                Button { Task { await model.setMarks(shift, waiting, .present) } } label: {
                    Label("Mark \(waiting.count == 1 ? "them" : "all \(waiting.count)") present", systemImage: "checkmark.circle.fill")
                }
            }
            ForEach(up + shown.filter { !upKeys.contains($0.key) }) { PersonRow(shift: shift, who: $0, signedUp: upKeys.contains($0.key)) }
        }
        .listRowBackground(Color.row)
        let adults = model.attendanceAdults.filter { w in
            keep(model.markStatus(shift, w)) && (q.isEmpty ? (model.signedUp(shift, w) || model.markStatus(shift, w) != nil) : w.name.localizedCaseInsensitiveContains(q))
        }
        Section("Adults") {
            if adults.isEmpty { Text(q.isEmpty ? "No parents or mentors signed up. Search to mark one." : "No parent or mentor matches that name.").foregroundStyle(.secondary) }
            ForEach(adults) { PersonRow(shift: shift, who: $0, signedUp: model.signedUp(shift, $0)) }
        }
        .listRowBackground(Color.row)
    }

    private var codeRow: some View {
        HStack {
            if let c = checkIn {
                Text(c.code).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check-in code").font(.subheadline.weight(.semibold))
                    Text("Present until \(Date(timeIntervalSince1970: (shift.start + AppModel.partialAfterMin * 60_000) / 1000).formatted(date: .omitted, time: .shortened)), Partial after.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("New code") { Task { checkIn = await model.startCheckIn(shift) } }.buttonStyle(.bordered)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Let everyone check themselves in").font(.subheadline.weight(.semibold))
                    Text("Students and adults scan or type a code.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Start") { Task { checkIn = await model.startCheckIn(shift) } }.buttonStyle(.borderedProminent)
            }
        }
        .task { if checkIn == nil, !model.demo { checkIn = await model.checkInCode(for: shift) } }
    }
}

private struct PersonRow: View {
    @Environment(AppModel.self) private var model
    let shift: Shift
    let who: AppModel.Who
    let signedUp: Bool

    var body: some View {
        let st = model.markStatus(shift, who)
        let rec = model.markRecord(shift, who)
        HStack(spacing: 12) {
            if who.uid.isEmpty { Avatar(name: who.name, photoURL: "", size: 32) } else { PersonAvatar(id: who.uid, size: 32) }
            VStack(alignment: .leading, spacing: 1) {
                Text(who.name)
                let note = [who.kind == "parent" ? "Parent" : who.kind == "mentor" ? "Mentor" : "",
                            rec?.source == "self" ? "Checked in at \(Date(timeIntervalSince1970: rec!.at / 1000).formatted(date: .omitted, time: .shortened))" : rec?.source == "noshow" ? "Signed up but didn't come" : ""]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !note.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if let st {
                menu { Pill(text: st.label, tint: st.tint) }
            } else {
                Button { Task { await model.setMarks(shift, [who], .present) } } label: { Text("Present") }
                    .buttonStyle(.bordered).tint(.green)
                menu { Image(systemName: "ellipsis.circle").font(.title3) }
            }
        }
        .buttonStyle(.borderless)
    }

    private func menu<L: View>(@ViewBuilder _ label: () -> L) -> some View {
        Menu {
            ForEach(MarkStatus.allCases, id: \.self) { s in
                Button { Task { await model.setMarks(shift, [who], s) } } label: { Label(s.label, systemImage: model.markStatus(shift, who) == s ? "checkmark" : "") }
            }
            Button("Not present", role: .destructive) { Task { await model.setMarks(shift, [who], nil) } }
        } label: { label() }
    }
}

// MARK: - Students grid

private struct StudentsGridPage: View {
    @Environment(AppModel.self) private var model
    @State private var cell: (shift: Shift, who: AppModel.Who)?

    var body: some View {
        let shifts = model.takeShifts
        // Each student's marks come from the index once; the cells are plain buttons sharing one dialog (a menu per
        // cell, students × meetings of them, is what made this page crawl)
        let rows = model.attendanceStudents.map { w -> (AppModel.Who, [String: MarkStatus], Score) in
            let list = model.markList(of: w)
            let marks = model.marks(of: w)
            return (w, marks, model.score(of: list.filter { marks[$0.meetingId] != nil }))
        }
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(rows, id: \.0.key) { w, marks, s in
                        HStack(spacing: 0) {
                            Text(w.name).lineLimit(1).frame(width: 130, alignment: .leading).padding(.leading, 16)
                            Text(s.score.formatted(.number.precision(.fractionLength(0...2)))).font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 52)
                            Text("\(s.unexcused)").font(.subheadline).foregroundStyle(s.unexcused > 0 ? .red : .secondary).frame(width: 40)
                            ForEach(shifts) { sh in
                                let st = marks[sh.id]
                                Button { cell = (sh, w) } label: {
                                    Circle().fill(st?.tint.opacity(0.25) ?? Color.secondary.opacity(0.1)).frame(width: 28, height: 28)
                                        .overlay { if let st { Text(st.short).font(.caption.weight(.bold)).foregroundStyle(st.tint) } }
                                        .frame(width: 44, height: 40).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(height: 40)
                        Divider()
                    }
                } header: {
                    HStack(spacing: 0) {
                        Text("Student").frame(width: 130, alignment: .leading).padding(.leading, 16)
                        Text("Score").frame(width: 52)
                        Text("Unex.").frame(width: 40)
                        ForEach(shifts) { sh in
                            VStack(spacing: 0) {
                                Text(Day.date(sh.date)?.formatted(.dateTime.month(.defaultDigits).day()) ?? sh.date).font(.caption.weight(.semibold))
                                Text(sh.online ? "⅓" : sh.weight > 1 ? "×\(Int(sh.weight))" : " ").font(.caption2)
                            }
                            .opacity(sh.counted ? 1 : 0.4).frame(width: 44)
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary).frame(height: 36).background(.bar)
                }
            }
            .padding(.bottom, 24)
        }
        .overlay { if rows.isEmpty { ContentUnavailableView("No students yet", systemImage: "person.3", description: Text("Add them on the Roster tab.")) } }
        .confirmationDialog(cell.map { "\($0.who.name) · \($0.shift.title)" } ?? "", isPresented: Binding(get: { cell != nil }, set: { if !$0 { cell = nil } }), titleVisibility: .visible) {
            if let c = cell {
                let cur = model.markStatus(c.shift, c.who)
                ForEach(MarkStatus.allCases, id: \.self) { s in
                    Button(cur == s ? "\(s.label) ✓" : s.label) { Task { await model.setMarks(c.shift, [c.who], s) } }
                }
                Button("Not present", role: .destructive) { Task { await model.setMarks(c.shift, [c.who], nil) } }
            }
        }
    }
}

// MARK: - Roster

private struct RosterPage: View {
    @Environment(AppModel.self) private var model
    @Binding var editing: RosterPerson?

    var body: some View {
        List {
            if !model.loaded.contains("roster") && !model.demo { SkeletonRows(count: 5).listRowBackground(Color.clear) }
            ForEach([("student", "Students"), ("parent", "Parents"), ("mentor", "Mentors")], id: \.0) { kind, title in
                let rows = model.roster.filter { $0.active && $0.kind == kind }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                Section("\(title) · \(rows.count)") {
                    if rows.isEmpty { Text("No one yet.").foregroundStyle(.secondary) }
                    ForEach(rows) { r in
                        Button { editing = r } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.name).foregroundStyle(.primary)
                                    let account = r.uid.isEmpty ? nil : model.person(r.uid)
                                    Text(account.map { "Board account: \($0.name)" } ?? "No board account").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if r.female && kind != "student" { Pill(text: "Female adult") }
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                .listRowBackground(Color.row)
            }
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.horizontal, 16, for: .scrollContent)
    }
}

private struct RosterForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let person: RosterPerson?
    @State private var name = ""
    @State private var kind = "student"
    @State private var linked = ""
    @State private var female = false
    @State private var active = true

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Role", selection: $kind) { Text("Student").tag("student"); Text("Parent").tag("parent"); Text("Mentor").tag("mentor") }
                Picker("Board account", selection: $linked) {
                    Text("Not linked").tag("")
                    ForEach(model.users.filter { $0.role != .pending }.sorted { $0.name < $1.name }) { Text($0.name).tag($0.id) }
                }
                Toggle("Female adult (for shift coverage)", isOn: $female)
                if person != nil { Toggle("On the team", isOn: $active) }
            }
            .navigationTitle(person?.name ?? "Add to the roster")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(person == nil ? "Add" : "Save") {
                        Task { await model.saveRoster(person, name: name, kind: kind, uid: linked, female: female, active: active); dismiss() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard let p = person else { return }
                name = p.name; kind = p.kind; linked = p.uid; female = p.female; active = p.active
            }
        }
    }
}
