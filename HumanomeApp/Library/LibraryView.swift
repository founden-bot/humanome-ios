import SwiftUI

/// The reference: every part by system, and the conditions the body can show.
struct LibraryView: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""
    @State private var found: [Int] = []

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section(tr("Body systems")) {
                        ForEach(app.atlas.systems) { s in
                            NavigationLink(value: s) {
                                HStack(spacing: 14) {
                                    Circle().fill(Color(uiColor: UIColor(hex: UInt32(s.swatch.dropFirst(), radix: 16) ?? 0x888888))).frame(width: 16, height: 16)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(s.label)
                                        Text(tr("{0} parts", app.atlas.parts.filter { $0.s == s.id }.count)).font(.subheadline).foregroundStyle(Theme.quiet)
                                    }
                                }
                            }
                        }
                    }
                    .listRowBackground(Theme.card)
                    ForEach(categories, id: \.self) { c in
                        Section(c) {
                            ForEach(app.atlas.conditions.filter { $0.c == c }) { condition in
                                NavigationLink(value: condition.id) { Text(condition.n) }
                            }
                        }
                        .listRowBackground(Theme.card)
                    }
                } else {
                    let conditions = app.atlas.conditions.filter { Atlas.fold($0.n + " " + ($0.m ?? "")).contains(Atlas.fold(query)) }
                    if conditions.isEmpty && found.isEmpty { ContentUnavailableView.search(text: query) }
                    ForEach(conditions) { c in NavigationLink(value: c.id) { Text(c.n) } }.listRowBackground(Theme.card)
                    ForEach(found, id: \.self) { i in Button { app.show(part: i) } label: { PartRow(index: i) } }.listRowBackground(Theme.card)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.page)
            .navigationTitle(tr("Library"))
            .searchable(text: $query, prompt: tr("Parts and conditions"))
            .onChange(of: query) { _, q in found = app.atlas.search(q) }
            .navigationDestination(for: Atlas.BodySystem.self) { SystemView(system: $0) }
            .navigationDestination(for: String.self) { id in
                if let c = app.atlas.conditions.first(where: { $0.id == id }) { ConditionView(condition: c) }
            }
        }
    }

    private var categories: [String] {
        app.atlas.conditions.reduce(into: [String]()) { if !$0.contains($1.c) { $0.append($1.c) } }
    }
}

/// A system's parts, A to Z.
struct SystemView: View {
    @Environment(AppModel.self) private var app
    let system: Atlas.BodySystem
    @State private var letters: [(letter: String, parts: [Int])] = []

    var body: some View {
        List {
            Section { Text(system.blurb).font(.callout).foregroundStyle(Theme.quiet) }.listRowBackground(Color.clear)
            ForEach(letters, id: \.letter) { group in
                Section(group.letter) {
                    ForEach(group.parts, id: \.self) { i in Button { app.show(part: i) } label: { PartRow(index: i) } }
                }
                .listRowBackground(Theme.card)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.page)
        .navigationTitle(system.label)
        .task {
            let parts = app.atlas.parts.indices.filter { app.atlas.parts[$0].s == system.id }
                .sorted { app.atlas.parts[$0].l.localizedStandardCompare(app.atlas.parts[$1].l) == .orderedAscending }
            letters = Dictionary(grouping: parts) { String(Atlas.fold(app.atlas.parts[$0].l).prefix(1)).uppercased() }
                .sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        }
    }
}

struct ConditionView: View {
    @Environment(AppModel.self) private var app
    let condition: Atlas.Condition

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let m = condition.m { Text(m).font(.callout).foregroundStyle(Theme.quiet) }
                Text(condition.t).font(.body).lineSpacing(4)
                VStack(spacing: 10) {
                    Button(tr("See it on the body")) { app.show(condition: condition) }.buttonStyle(PrimaryButton())
                    Button(tr("Ask about it")) { app.ask(tr("What happens in the body with {0}?", Words.inside(condition.n))) }.buttonStyle(QuietButton())
                }
                if let signs = condition.g, !signs.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tr("Common signs")).font(.headline)
                        ForEach(signs, id: \.self) { Text($0).font(.callout) }
                    }
                    .card()
                }
                Text(tr("For learning only. This is not medical advice; for your own health, ask a clinician.")).font(.footnote).foregroundStyle(Theme.quiet)
            }
            .padding(20)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.page)
        .navigationTitle(condition.n)
    }
}
