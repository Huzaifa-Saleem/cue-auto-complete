import SwiftUI

/// One row in the command palette.
struct CommandItem: Identifiable {
    enum Kind {
        case insertSuggestion(String)
        case rewrite(RewriteAction)
        case dictate
        case pauseToggle(Bool)     // currently enabled?
        case settings
        case ask(String)           // free prompt
    }

    let id = UUID()
    let title: String
    let subtitle: String?
    let icon: String
    let kind: Kind
}

final class CommandPaletteModel: ObservableObject {
    @Published var query = ""
    @Published var baseItems: [CommandItem] = []
    @Published var selected = 0
    @Published var busy = false
    @Published var status: String?

    var onRun: (CommandItem) -> Void = { _ in }
    var onCancel: () -> Void = {}

    /// The visible rows: an "Ask AI" row when there's a query, then matching items.
    var rows: [CommandItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        var result: [CommandItem] = []
        if q.count >= 2 {
            result.append(CommandItem(title: "Ask: “\(q)”",
                                      subtitle: "Insert the answer at your cursor",
                                      icon: "arrow.turn.down.left", kind: .ask(q)))
        }
        let lower = q.lowercased()
        let matches = q.isEmpty ? baseItems : baseItems.filter {
            $0.title.lowercased().contains(lower) || ($0.subtitle?.lowercased().contains(lower) ?? false)
        }
        result.append(contentsOf: matches)
        return result
    }

    func move(_ delta: Int) {
        let count = rows.count
        guard count > 0 else { return }
        selected = (selected + delta + count) % count
    }

    func runSelected() {
        let r = rows
        guard r.indices.contains(selected) else { return }
        onRun(r[selected])
    }
}

struct CommandPaletteView: View {
    @ObservedObject var model: CommandPaletteModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            if let status = model.status {
                Label(status, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            } else if model.busy {
                HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Working…").foregroundStyle(.secondary); Spacer() }
                    .padding(12)
            } else {
                list
            }
        }
        .frame(width: 460)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))
        .tint(Theme.accent.solid)
        .onKeyPress(.downArrow) { model.move(1); return .handled }
        .onKeyPress(.upArrow) { model.move(-1); return .handled }
        .onKeyPress(.escape) { model.onCancel(); return .handled }
        .onAppear { focused = true }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.accent.solid)
            TextField("Search actions, or ask anything…", text: $model.query)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($focused)
                .onChange(of: model.query) { _, _ in model.selected = 0 }
                .onSubmit { model.runSelected() }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, item in
                        row(item, active: index == model.selected)
                            .id(index)
                            .onTapGesture { model.selected = index; model.runSelected() }
                    }
                }
                .padding(.vertical, 6)
            }
            .frame(maxHeight: 340)
            .onChange(of: model.selected) { _, new in withAnimation(.easeOut(duration: 0.1)) { proxy.scrollTo(new, anchor: .center) } }
        }
    }

    private func row(_ item: CommandItem, active: Bool) -> some View {
        HStack(spacing: 11) {
            Image(systemName: item.icon).frame(width: 22).foregroundStyle(Theme.icon)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).lineLimit(1)
                if let subtitle = item.subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(active ? Theme.accentSoft : .clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .animation(Theme.snappy, value: active)
    }
}
