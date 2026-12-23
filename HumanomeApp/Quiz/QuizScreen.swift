import StoreKit
import SwiftUI

/// A round on the 3D body, from its first question to its score.
struct QuizScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var width
    @State private var round: QuizRound
    @State private var cardHeight: CGFloat = 300

    init(launch: QuizLaunch, atlas: Atlas, log: StudyLog) {
        _round = State(initialValue: QuizRound(launch: launch, atlas: atlas, log: log))
    }

    var body: some View {
        Group {
            if round.phase == .done {
                ScoreView(round: round, close: { dismiss() }, again: again)
            } else if width == .regular {
                HStack(spacing: 0) {
                    ZStack(alignment: .top) {
                        BodyView(controller: round.controller, top: 70).ignoresSafeArea()
                        header
                    }
                    ScrollView { card.padding(20) }
                        .frame(width: 400)
                        .background(Theme.card)
                }
            } else {
                ZStack(alignment: .bottom) {
                    BodyView(controller: round.controller, top: 104, bottom: cardHeight).ignoresSafeArea()
                    VStack { header; Spacer() }
                    card
                        .padding(18)
                        .floating(in: .rect(cornerRadius: 26))
                        .padding(.horizontal, 10)
                        .padding(.bottom, 4)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 + 34 }
                }
            }
        }
        .background(Theme.stage)
        .task { round.start() }
        .sensoryFeedback(trigger: round.phase) { _, now in
            if case .answered(let right, _) = now { return right ? .success : .error }
            if case .aimed = now { return .selection }
            return nil
        }
        .animation(.snappy(duration: 0.28), value: round.phase)
    }

    private func again(_ launch: QuizLaunch) {
        round = QuizRound(launch: launch, atlas: app.atlas, log: app.log)
        round.start()
    }

    private var header: some View {
        HStack(spacing: 14) {
            FloatingButton(title: tr("Close quiz"), icon: "xmark") { dismiss() }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(round.launch.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Spacer()
                    Text(tr("{0} of {1}", round.index + 1, round.questions.count)).font(.subheadline).foregroundStyle(Theme.quiet).monospacedDigit()
                }
                HStack(spacing: 3) {
                    ForEach(round.questions.indices, id: \.self) { i in
                        Capsule().fill(tint(i)).frame(height: 4)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .floating(in: .rect(cornerRadius: 16))
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    private func tint(_ i: Int) -> Color {
        if i < round.results.count { return round.results[i].right ? Theme.right : Theme.wrong }
        return i == round.index ? Color.primary.opacity(0.5) : Color.primary.opacity(0.14)
    }

    // MARK: The question

    @ViewBuilder private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch round.phase {
            case .answered(let right, let said): verdict(right, said)
            default:
                prompt
                if round.launch.level == .find { findControls } else { options }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var prompt: some View {
        switch round.launch.level {
        case .name:
            Text(round.structure.pin == nil ? tr("What is lit?") : tr("What does the pin mark?")).font(.title3.weight(.semibold))
        case .find:
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("Find")).font(.subheadline).foregroundStyle(Theme.quiet)
                Text(round.structure.n).font(.title2.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
        case .describe:
            ScrollView {
                clue.font(.callout).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: width == .regular ? 320 : 150)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var clue: Text {
        (round.structure.clue ?? []).reduce(Text("")) { t, run in
            run.a == nil ? t + Text(run.t) : t + Text("_____").foregroundColor(Theme.brand).bold()
        }
    }

    private var options: some View {
        VStack(spacing: 8) {
            ForEach(Array(round.question.options.enumerated()), id: \.offset) { i, name in
                Button { round.choose(i) } label: {
                    Text(name)
                        .font(.body)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                        .padding(.horizontal, 15)
                        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 13))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("option-\(i)")
            }
        }
        .disabled(!round.ready)
    }

    @ViewBuilder private var findControls: some View {
        if case .aimed(let part) = round.phase {
            HStack(spacing: 10) {
                Button(tr("Hide it")) { round.hideAimed() }.buttonStyle(QuietButton())
                Button(tr("Choose this")) { round.chooseAimed() }.buttonStyle(PrimaryButton())
            }
            .accessibilityHint(app.atlas.parts[part].s)
        } else {
            HStack {
                Text(tr("Tap it on the body. Drag to turn, pinch to zoom.")).font(.subheadline).foregroundStyle(Theme.quiet)
                Spacer(minLength: 8)
                Button(tr("Show me")) { round.giveUp() }.buttonStyle(QuietButton(wide: false)).disabled(!round.ready)
            }
        }
    }

    private func verdict(_ right: Bool, _ said: String?) -> some View {
        let s = round.structure
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: right ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(right ? Theme.right : Theme.wrong)
                VStack(alignment: .leading, spacing: 3) {
                    Text(s.n).font(.title3.weight(.semibold))
                    if let e = s.e { Text(e).font(.subheadline).foregroundStyle(Theme.quiet) }
                    if !right, let wrong = said ?? round.picked.map({ round.question.options[$0] }) {
                        Text(tr("You chose {0}", wrong)).font(.subheadline).foregroundStyle(Theme.quiet)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel((right ? tr("Right") : tr("Not quite")) + ". " + s.n)
            if let f = s.f {
                Text(f).font(.callout).lineSpacing(2).lineLimit(width == .regular ? nil : 5).fixedSize(horizontal: false, vertical: true)
            }
            Button(round.index + 1 == round.questions.count ? tr("See your score") : tr("Next")) { round.next() }
                .buttonStyle(PrimaryButton())
                .accessibilityIdentifier("next")
        }
    }
}

/// The score, what to look at again, and the next thing worth doing.
struct ScoreView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.requestReview) private var requestReview
    let round: QuizRound
    let close: () -> Void
    let again: (QuizLaunch) -> Void

    private var builder: QuizBuilder { QuizBuilder(atlas: app.atlas) }
    private var share: Double { round.questions.isEmpty ? 0 : Double(round.rightCount) / Double(round.questions.count) }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Spacer()
                    FloatingButton(title: tr("Close"), icon: "xmark", action: close)
                }
                VStack(spacing: 14) {
                    ZStack {
                        Ring(value: share, width: 11, tint: share >= 0.7 ? Theme.right : Theme.brand).frame(width: 132, height: 132)
                        VStack(spacing: 0) {
                            Text("\(round.rightCount)").font(.system(size: 42, weight: .semibold)).monospacedDigit()
                            Text(tr("of {0}", round.questions.count)).font(.subheadline).foregroundStyle(Theme.quiet)
                        }
                    }
                    Text(round.launch.title).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                    Text(line).font(.callout).foregroundStyle(Theme.quiet).multilineTextAlignment(.center)
                }
                if round.launch.sample && !app.pro.isOn { offer } else { steps }
                if !round.missed.isEmpty { misses }
            }
            .padding(20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.page)
        .task {
            // After the score has been read, so the store's sheet does not cover it.
            try? await Task.sleep(for: .seconds(2.5))
            let rounds = app.log.saved.best.values.reduce(0) { $0 + $1.rounds }
            if !Task.isCancelled, Rating.take(rounds: rounds, share: share) { requestReview() }
        }
    }

    private var line: String {
        if round.missed.isEmpty { return tr("Every one right.") }
        return round.missed.count == 1 ? tr("One to look at again.") : tr("{0} to look at again.", round.missed.count)
    }

    @ViewBuilder private var offer: some View {
        if let set = round.launch.set {
            let n = builder.size(set, round.launch.level)
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("That was {0} of {1} structures", round.questions.count, n)).font(.headline)
                Text(tr("Pro opens the whole quiz, and all {0} quizzes at every level.", app.atlas.sets.count)).font(.callout).foregroundStyle(Theme.quiet)
                Button(tr("See Pro")) {
                    close()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { app.proPage = round.launch.level == .name ? .quizzes : .level(round.launch.level.rawValue) }
                }
                .buttonStyle(PrimaryButton())
            }
            .card()
        }
    }

    private var steps: some View {
        VStack(spacing: 10) {
            if let set = round.launch.set {
                Button(tr("Another round")) { again(QuizLaunch(set: set, level: round.launch.level, sample: false)) }.buttonStyle(PrimaryButton())
                let levels = builder.levels(of: set)
                if let next = levels.first(where: { $0.rawValue != round.launch.level.rawValue && app.log.best(set.id, $0) == nil }),
                   let label = app.atlas.levels.first(where: { $0.id == next.rawValue })?.label {
                    Button(tr("Try {0}", label)) { again(QuizLaunch(set: set, level: next, sample: !app.pro.isOn)) }.buttonStyle(QuietButton())
                }
            } else {
                Button(tr("Done"), action: close).buttonStyle(PrimaryButton())
            }
        }
    }

    private var misses: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("Look at these again")).font(.headline).padding(.bottom, 8)
            ForEach(round.missed, id: \.self) { i in
                let s = app.atlas.structures[i]
                Button {
                    guard let part = s.r else { return }
                    close()
                    app.show(part: part)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.n).font(.body)
                            if let e = s.e { Text(e).font(.subheadline).foregroundStyle(Theme.quiet) }
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.quiet)
                    }
                    .padding(.vertical, 11)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if i != round.missed.last { Divider() }
            }
        }
        .card()
    }
}
