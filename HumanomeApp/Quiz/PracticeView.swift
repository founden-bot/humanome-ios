import SwiftUI

/// Every quiz, grouped as the site groups them, with what this student has done so far.
struct PracticeView: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""
    @State private var chosen: Chosen?

    private struct Chosen: Identifiable { let set: Atlas.QuizSet; var id: String { self.set.id } }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    Section { today }.listRowInsets(.init()).listRowBackground(Color.clear)
                    ForEach(app.atlas.sections) { section in
                        let sets = app.atlas.sets.filter { $0.section == section.id }
                        Section(section.title) { ForEach(sets) { row($0) } }
                    }
                } else {
                    let found = matches
                    if found.isEmpty { ContentUnavailableView.search(text: query) }
                    ForEach(found) { row($0) }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.page)
            .navigationTitle(tr("Practice"))
            .searchable(text: $query, prompt: tr("Cranial nerves, forearm, skull"))
            .sheet(item: $chosen) { SetView(set: $0.set) }
        }
    }

    private var matches: [Atlas.QuizSet] {
        let words = Atlas.fold(query).split(separator: " ").map(String.init)
        return app.atlas.sets.filter { s in
            let text = Atlas.fold(s.title + " " + s.blurb)
            return words.allSatisfy { text.contains($0) }
        }
    }

    private func row(_ set: Atlas.QuizSet) -> some View {
        Button { chosen = Chosen(set: set) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(set.title).font(.body.weight(.medium)).foregroundStyle(Color.primary)
                    Text(tr("{0} structures", set.items.count)).font(.subheadline).foregroundStyle(Theme.quiet)
                }
                Spacer(minLength: 8)
                if let best = app.log.best(set.id) {
                    ZStack {
                        Ring(value: best, width: 3.5, tint: best >= 0.7 ? Theme.right : Theme.brand)
                        Text("\(Int((best * 100).rounded()))").font(.caption.weight(.semibold)).monospacedDigit()
                    }
                    .frame(width: 36, height: 36)
                    .accessibilityLabel(tr("Best score {0} percent", Int((best * 100).rounded())))
                } else if !set.isFree && !app.pro.isOn {
                    ProMark()
                }
            }
            .padding(.vertical, 3)
            .contentShape(.rect)
        }
        .accessibilityIdentifier("set-\(set.id)")
        .listRowBackground(Theme.card)
    }

    @ViewBuilder private var today: some View {
        let misses = app.log.saved.misses
        if app.log.saved.answered == 0 {
            if let first = app.atlas.sets.first(where: \.isFree) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("Start with {0}", Words.inside(first.title))).font(.title3.weight(.semibold))
                        Text(tr("Parts light up on the 3D body. You name them.")).font(.callout).foregroundStyle(Theme.quiet)
                    }
                    Button(tr("Start")) { app.practise(first, level: .name) }.buttonStyle(PrimaryButton()).accessibilityIdentifier("start-first")
                }
                .card(padding: 18)
            }
        } else {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 0) {
                    figure("\(app.log.streak())", app.log.streak() == 1 ? tr("day in a row") : tr("days in a row"))
                    figure("\(app.log.saved.answered.formatted())", tr("answered"))
                    figure("\(Int((Double(app.log.saved.right) / Double(max(1, app.log.saved.answered)) * 100).rounded()))%", tr("right"))
                }
                if misses.count >= QuizBuilder.minimum {
                    Button(tr("Review {0} you missed", misses.count)) {
                        let ids = app.atlas.structures.indices.filter { misses[app.atlas.structures[$0].id] != nil }
                        app.quiz = QuizLaunch(set: nil, level: .name, sample: false, only: Array(ids))
                    }
                    .buttonStyle(PrimaryButton())
                }
            }
            .card(padding: 18)
        }
    }

    private func figure(_ n: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(n).font(.title2.weight(.semibold)).monospacedDigit()
            Text(label).font(.footnote).foregroundStyle(Theme.quiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One quiz: how it can be asked, and what it covers.
struct SetView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let set: Atlas.QuizSet

    private var builder: QuizBuilder { QuizBuilder(atlas: app.atlas) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(set.blurb).font(.callout).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 10) {
                        ForEach(builder.levels(of: set)) { level in
                            if let l = app.atlas.levels.first(where: { $0.id == level.rawValue }) { levelRow(level, l) }
                        }
                    }
                    if !app.pro.isOn && !set.isFree {
                        Text(tr("Without Pro you get the same {0} questions of this quiz each time.", app.atlas.rules.sample)).font(.footnote).foregroundStyle(Theme.quiet)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tr("What it covers")).font(.headline)
                        let names = set.items.map { app.atlas.structures[$0].n }
                        Text(names.prefix(40).joined(separator: ", ") + (names.count > 40 ? tr(", and {0} more", names.count - 40) : ""))
                            .font(.callout).foregroundStyle(Theme.quiet).lineSpacing(3)
                    }
                }
                .padding(20)
            }
            .background(Theme.page)
            .navigationTitle(set.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func levelRow(_ level: QuizLevel, _ l: Atlas.Level) -> some View {
        let open = app.pro.isOn || (set.isFree && level == .name)
        return Button {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { app.practise(set, level: level) }
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l.label).font(.headline).foregroundStyle(Color.primary)
                    Text(Self.how[level]!).font(.subheadline).foregroundStyle(Theme.quiet).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 6)
                if let b = app.log.best(set.id, level) {
                    Text("\(Int((b * 100).rounded()))%").font(.subheadline.weight(.semibold)).foregroundStyle(b >= 0.7 ? Theme.right : Theme.quiet).monospacedDigit()
                } else if !open {
                    Text(tr("Try {0}", app.atlas.rules.sample)).font(.subheadline).foregroundStyle(Theme.brand)
                }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.quiet)
            }
            .card()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("level-\(level.rawValue)")
    }

    private static let how: [QuizLevel: String] = [
        .name: tr("A structure lights up. Pick its name."),
        .find: tr("You get the name. Tap it on the body."),
        .describe: tr("Read what it does. Pick what it is."),
    ]
}
