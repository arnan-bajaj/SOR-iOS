import SwiftUI

struct NewTaskView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var subteamId: String?
    var columnId: String?
    /// Set when the form is the Create tab rather than a sheet: Cancel and Add call it (back to the last tab) instead of dismissing.
    var onDone: (() -> Void)?

    @State private var title = ""
    @State private var notes = ""
    @State private var board = ""
    @State private var owners: [String] = []
    @State private var hasDue = false
    @State private var due = Date().addingTimeInterval(7 * 86400)
    @State private var priority = Priority.med
    @State private var saving = false
    @State private var pickingPeople = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        HeroPage { hero } content: {
            RowGroup {
                TextField("What needs doing?", text: $title, axis: .vertical).type(.title).focused($titleFocused).groupRow()
                TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...).groupRow()
            }
            RowGroup(footer: "Slack reminds the owner when 90% of the time is up, like tasks made on the website.") {
                choice("Board", model.subteam(board)?.name ?? "Pick one") {
                    Picker("Board", selection: $board) { ForEach(model.boards) { Text($0.name).tag($0.id) } }
                }
                Button { pickingPeople = true } label: {
                    row("Owner", owners.isEmpty ? "Nobody yet" : owners.compactMap { model.person($0)?.firstName }.joined(separator: ", "), "chevron.right")
                }
                Toggle("Due date", isOn: $hasDue.animation()).groupRow()
                if hasDue { DatePicker("Due", selection: $due, displayedComponents: .date).groupRow() }
                choice("Priority", priority.label) {
                    Picker("Priority", selection: $priority) { ForEach(Priority.allCases) { Text($0.label).tag($0) } }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $pickingPeople) { PeoplePicker(selected: owners) { owners = $0 } }
        .onAppear {
            if board.isEmpty {
                let mine = model.profile?.subteamIds.first { id in model.boards.contains { $0.id == id } }
                board = (subteamId.flatMap { id in model.boards.first { $0.id == id }?.id }) ?? mine ?? model.boards.first?.id ?? ""
            }
            if owners.isEmpty { owners = [model.uid] }
            titleFocused = true
        }
        .presentationDragIndicator(.visible)
    }

    private var canAdd: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty && !board.isEmpty && !saving }

    private var hero: some View {
        HStack(alignment: .top, spacing: Space.tight) {
            HeroTitle(eyebrow: model.currentSeason.name, title: "New task", detail: boardLine)
            Button { finish() } label: {
                Image(systemName: "xmark").glyph(.button, .semibold).frame(width: 44, height: 44).background(.primary.opacity(0.12), in: Circle())
            }
            .accessibilityLabel("Cancel")
            Button { save() } label: {
                ZStack {
                    Text("Add").type(.heading).opacity(saving ? 0 : 1)
                    if saving { ProgressView().tint(Color.page) }
                }
                .padding(.horizontal, Space.s2).frame(minHeight: 44)
                .foregroundStyle(canAdd || saving ? AnyShapeStyle(Color.page) : AnyShapeStyle(.primary.opacity(0.4)))
                .background(.primary.opacity(canAdd || saving ? 1 : 0.12), in: Capsule())
            }
            .disabled(!canAdd)
        }
        .buttonStyle(PressableStyle())
        .foregroundStyle(.primary)
        .padding(.top, onDone == nil ? Space.s2 : 0) // a sheet has a grabber up there
        .heroSurface()
    }

    private func row(_ name: String, _ value: String, _ symbol: String) -> some View {
        HStack(spacing: Space.s1) {
            Text(name).foregroundStyle(Color.primary)
            Spacer(minLength: Space.s1)
            Text(value).foregroundStyle(Color.secondary).multilineTextAlignment(.trailing)
            Image(systemName: symbol).type(.note, .semibold).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
    }

    /// A row that opens a menu of choices
    private func choice<P: View>(_ name: String, _ value: String, @ViewBuilder _ picker: () -> P) -> some View {
        Menu { picker().pickerStyle(.inline).labelsHidden() } label: { row(name, value, "chevron.up.chevron.down").groupRow() }.menuStyle(.button).buttonStyle(.plain)
            .rowLine() // a menu leaves out what its label draws over itself
    }

    /// Lit in the colour of the board it's going on
    private var boardLine: String { model.subteam(board).map { "For \($0.name)" } ?? "Pick a board" }

    private func finish() {
        if let onDone { onDone() } else { dismiss() }
    }

    private func save() {
        saving = true
        let col = columnId.flatMap { id in model.columns(for: board).contains { $0.id == id } ? id : nil }
        Task {
            do {
                try await model.createTask(title: title, description: notes, subteamId: board, columnId: col, assignees: owners,
                                           dueDate: hasDue ? Day.iso(due) : "", priority: priority)
                model.toast = "Task added"
                saving = false
                finish()
            } catch {
                model.toast = AppModel.friendly(error)
                saving = false
            }
        }
    }
}
