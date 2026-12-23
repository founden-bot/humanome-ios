import SwiftUI

/// The body, with search and layers above it and the open part or the tutor below it (beside it on iPad).
struct ExploreView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var width
    @State private var searching = false
    @State private var layers = false
    @State private var panelHeight: CGFloat = 90
    @State private var screen: CGFloat = 800
    @State private var question = ""
    @FocusState private var typing: Bool

    /// What the tab bar covers of the body, which is drawn behind it.
    private static let tabBar: CGFloat = 80

    private var explore: ExploreModel { app.explore }
    private var wide: Bool { width == .regular }

    var body: some View {
        @Bindable var tutor = app.tutor
        Group {
            if wide {
                HStack(spacing: 0) {
                    ZStack(alignment: .top) { stage(bottom: 20); controls }
                    sidePanel.frame(width: 390).background(Theme.card)
                }
            } else {
                ZStack(alignment: .bottom) {
                    stage(bottom: panelHeight + Self.tabBar)
                    VStack { controls; Spacer(minLength: 0) }
                    bottomPanel
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelHeight = $0 }
                }
            }
        }
        .background(Theme.stage)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screen = $0 }
        .task { explore.start() }
        .sheet(isPresented: $searching) { SearchView { app.show(part: $0) } }
        .sheet(isPresented: $layers) { LayersView() }
        .sheet(item: $tutor.awaitingConsent) { _ in ConsentView() }
        .animation(.snappy(duration: 0.3), value: explore.part)
        .animation(.snappy(duration: 0.3), value: explore.lit)
        .animation(.snappy(duration: 0.3), value: app.tutor.isOpen)
        .sensoryFeedback(.selection, trigger: explore.part)
    }

    private func stage(bottom: CGFloat) -> some View {
        BodyView(controller: explore.controller, top: 110, bottom: bottom)
            .ignoresSafeArea()
            .overlay {
                if !explore.ready { ProgressView().controlSize(.large).accessibilityLabel(tr("Loading the body")) }
            }
    }

    private var controls: some View {
        HStack(alignment: .top, spacing: 10) {
            Button { searching = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.quiet)
                    Text(tr("Search {0} parts", app.atlas.parts.count.formatted())).foregroundStyle(Theme.quiet).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .frame(height: 46)
                .floating(in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 420)
            .accessibilityLabel(tr("Search the body"))
            .accessibilityIdentifier("search")
            if wide { Spacer(minLength: 0) }
            VStack(spacing: 10) {
                FloatingButton(title: tr("Layers"), icon: "square.3.layers.3d", on: false) { layers = true }
                    .accessibilityIdentifier("layers")
                if explore.moved {
                    FloatingButton(title: tr("Back to the whole body"), icon: "arrow.up.left.and.down.right.and.arrow.up.right.and.down.left") { explore.home() }
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
                if !explore.hidden.isEmpty {
                    FloatingButton(title: tr("Show hidden parts"), icon: "eye") { explore.unhide() }
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .animation(.snappy(duration: 0.25), value: explore.moved)
        .animation(.snappy(duration: 0.25), value: explore.hidden)
    }

    // MARK: Below the body, on iPhone

    private var bottomPanel: some View {
        VStack(spacing: 8) {
            if app.tutor.isOpen {
                ChatPanel()
                    .frame(height: typing ? min(230, screen * 0.36) : screen * 0.46)
                    .floating(in: .rect(cornerRadius: 26))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let i = explore.part {
                PartCard(index: i, close: { explore.clear() })
                    .padding(18)
                    .floating(in: .rect(cornerRadius: 26))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(i)
            } else if let lit = explore.lit {
                litLine(lit)
            }
            askBar.floating(in: .rect(cornerRadius: 25))
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }

    private func litLine(_ lit: ExploreModel.Lit) -> some View {
        HStack(spacing: 10) {
            Text(lit.title).font(.subheadline.weight(.medium)).lineLimit(2)
            Spacer(minLength: 0)
            Button { explore.clear(); explore.home() } label: { Image(systemName: "xmark").font(.footnote.weight(.semibold)).frame(width: 32, height: 32).contentShape(.rect) }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Stop highlighting"))
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .floating(in: .rect(cornerRadius: 20))
    }

    private var askBar: some View {
        HStack(spacing: 8) {
            TextField(placeholder, text: $question, axis: .vertical)
                .lineLimit(1 ... 4)
                .focused($typing)
                .submitLabel(.send)
                .onSubmit(send)
                .onChange(of: question) { _, now in
                    if now.hasSuffix("\n") { question = String(now.dropLast()); send() }
                }
                .padding(.vertical, 13)
                .accessibilityIdentifier("ask")
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Theme.brandFill, in: .circle)
            }
            .buttonStyle(.plain)
            .disabled(blank || app.tutor.thinking)
            .opacity(blank || app.tutor.thinking ? 0.35 : 1)
            .accessibilityLabel(tr("Send"))
            .accessibilityIdentifier("send-question")
        }
        .padding(.leading, 18)
        .padding(.trailing, 7)
    }

    private var blank: Bool { question.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 }

    private var placeholder: String {
        if let i = explore.part, !app.tutor.isOpen {
            let name = Atlas.unsided(app.atlas.parts[i].l)
            return name.count > 22 ? tr("Ask about this part") : tr("Ask about the {0}", Words.inside(name))
        }
        return app.tutor.messages.isEmpty ? tr("Ask about the body") : tr("Ask a follow-up")
    }

    private func send() {
        guard !blank else { return }
        let q = question
        question = ""
        typing = false
        let part = explore.part.map { app.atlas.parts[$0] }
        Task { await app.tutor.send(q, part: part) }
    }

    // MARK: Beside the body, on iPad

    private var sidePanel: some View {
        VStack(spacing: 0) {
            if let i = explore.part, !app.tutor.isOpen {
                ScrollView { PartCard(index: i, full: true, close: { explore.clear() }).padding(22).id(i) }
            } else {
                ChatPanel()
            }
            askBar
                .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 24))
                .padding(14)
        }
    }
}

/// The open part: what it is, and what to do with it.
struct PartCard: View {
    @Environment(AppModel.self) private var app
    let index: Int
    var full = false
    let close: () -> Void
    @State private var more = false

    private var part: Atlas.Part { app.atlas.parts[index] }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(part.l).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    if let latin = part.latin { Text(latin).font(.subheadline).italic() }
                    Text([part.c, app.atlas.system(part.s)?.label].compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(Theme.quiet)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("part-title")
                Spacer(minLength: 8)
                Button(action: close) {
                    Image(systemName: "xmark").font(.footnote.weight(.semibold)).frame(width: 32, height: 32).background(Color.primary.opacity(0.07), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Close"))
            }
            Text(part.t)
                .font(.callout)
                .lineSpacing(2)
                .lineLimit(full || more ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
                .onTapGesture { withAnimation(.snappy) { more.toggle() } }
            if full || more { details }
            HStack(spacing: 8) {
                Button { app.explore.toggleFocus() } label: { Label(app.explore.focused ? tr("Whole body") : tr("Focus"), systemImage: app.explore.focused ? "figure.stand" : "scope") }
                if let quiz = app.atlas.quizzes(for: index, limit: 1).first {
                    Button { app.practise(quiz, level: .name) } label: { Label(tr("Quiz"), systemImage: "checkmark.circle") }
                }
                // A picture alone: in most languages three words do not fit here, and the quiz has to.
                Button { app.explore.hidePart() } label: { Label(tr("Hide"), systemImage: "eye.slash") }.labelStyle(.iconOnly)
                if !full {
                    Button { withAnimation(.snappy) { more.toggle() } } label: { Image(systemName: more ? "chevron.down" : "chevron.up").frame(width: 14) }
                        .accessibilityLabel(more ? tr("Less") : tr("More"))
                }
            }
            .labelStyle(.titleAndIcon)
            .buttonStyle(QuietButton(wide: false))
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let i = part.pi, let label = part.pl { relation(label, [i]) }
            if let o = part.o { relation(tr("Other side"), [o]) }
            if let c = part.ci, let label = part.cl { relation(label, Array(c.prefix(full ? 24 : 6))) }
            if part.u != nil, let h = part.h {
                Link(destination: Links.page(h)) { Text(tr("Text from Wikipedia, CC BY-SA 4.0")).font(.footnote).underline() }
                    .foregroundStyle(Theme.quiet)
            }
        }
    }

    private func relation(_ label: String, _ parts: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.footnote).foregroundStyle(Theme.quiet)
            Wrap(gap: 6) {
                ForEach(parts, id: \.self) { i in
                    Button(app.atlas.parts[i].l) { app.explore.open(i, bring: true) }.buttonStyle(QuietButton(wide: false)).lineLimit(1)
                }
            }
        }
    }
}

/// Which systems are drawn.
struct LayersView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var explore = app.explore
        NavigationStack {
            List {
                Section {
                    ForEach(app.atlas.systems) { s in
                        Toggle(isOn: Binding(get: { explore.systems.contains(s.id) }, set: { explore.set(s.id, on: $0) })) {
                            HStack(spacing: 12) {
                                Circle().fill(Color(uiColor: UIColor(hex: UInt32(s.swatch.dropFirst(), radix: 16) ?? 0x888888))).frame(width: 16, height: 16)
                                Text(s.label)
                            }
                        }
                        .swipeActions { Button(tr("Only this")) { explore.only(s.id) }.tint(Theme.brandFill) }
                    }
                }
                Section {
                    Toggle(tr("Fascia and membranes"), isOn: $explore.sheets)
                } footer: {
                    Text(tr("The sheets that wrap muscles and organs. Off, so you see what lies under them."))
                }
                Section {
                    Toggle(tr("External genitals"), isOn: $explore.genitals).accessibilityIdentifier("layer-genitals")
                } footer: {
                    Text(tr("Off until you turn them on, open one of these parts, or play a quiz that asks for them."))
                }
                Button(tr("Reset the body")) { explore.resetLayers(); dismiss() }
            }
            .tint(Theme.brandFill)
            .navigationTitle(tr("Layers"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Finding a part by any of its names.
struct SearchView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let open: (Int) -> Void
    @State private var query = ""
    @State private var found: [Int] = []
    @State private var shown = true

    private static let first = ["heart", "brain", "liver", "stomach", "kidneys", "lungs"]

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section(tr("Start with")) {
                        ForEach(Self.first.filter { app.atlas.affects[$0] != nil }, id: \.self) { id in
                            Button(app.atlas.affects[id]!.label) { dismiss(); app.explore.light(affects: [id]) }.foregroundStyle(Color.primary)
                        }
                    }
                } else if found.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    ForEach(found, id: \.self) { i in
                        Button { dismiss(); open(i) } label: { PartRow(index: i) }
                    }
                }
            }
            .listStyle(.plain)
            .searchable(text: $query, isPresented: $shown, placement: .navigationBarDrawer(displayMode: .always), prompt: tr("Femur, vagus nerve, calf muscle"))
            .autocorrectionDisabled()
            .onChange(of: query) { _, q in found = app.atlas.search(q) }
            .navigationTitle(tr("Search"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { dismiss() } } }
        }
    }
}

struct PartRow: View {
    @Environment(AppModel.self) private var app
    let index: Int
    var body: some View {
        let p = app.atlas.parts[index]
        HStack(spacing: 12) {
            Circle().fill(Color(uiColor: UIColor(hex: UInt32((app.atlas.system(p.s)?.swatch ?? "#888888").dropFirst(), radix: 16) ?? 0x888888))).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.l).foregroundStyle(Color.primary)
                if let c = p.c { Text(c).font(.subheadline).foregroundStyle(Theme.quiet) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}
