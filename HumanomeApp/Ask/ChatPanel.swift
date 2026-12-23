import SwiftUI

/// The conversation with the tutor. Each answer lights the organs it is about on the body beside it.
struct ChatPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var width

    private var tutor: Tutor { app.tutor }
    static let starters = [tr("How does blood flow through the heart?"), tr("What does the liver do?"), tr("Why does a pinched nerve hurt?"), tr("What happens in the body during a stroke?")]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("Ask")).font(.headline)
                Spacer()
                if !tutor.messages.isEmpty {
                    Button(tr("New chat")) { tutor.startOver(); app.explore.clear(); app.explore.home() }.font(.subheadline).disabled(tutor.thinking)
                }
                if width != .regular || app.explore.part != nil {
                    Button { tutor.isOpen = false } label: { Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).frame(width: 34, height: 34).contentShape(.rect) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Close chat"))
                }
            }
            .padding(.leading, 18)
            .padding(.trailing, 10)
            .frame(height: 46)
            Divider().opacity(0.6)
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if tutor.messages.isEmpty && !tutor.thinking { opening }
                        ForEach(tutor.messages) { MessageView(message: $0).id($0.id) }
                        if tutor.thinking {
                            HStack(spacing: 10) { ProgressView(); Text(tr("Looking at the body")).font(.callout).foregroundStyle(Theme.quiet) }.id("thinking")
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: tutor.messages.count) { _, _ in
                    // An answer is read from its start, so the question that asked it goes to the top.
                    let to = tutor.messages.last { if case .question = $0.kind { true } else { false } }?.id
                    withAnimation(.snappy) { scroll.scrollTo(to, anchor: .top) }
                }
            }
        }
    }

    private var opening: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Ask anything about the body. The answer lights up the parts it is about.")).font(.callout).foregroundStyle(Theme.quiet)
            ForEach(Self.starters, id: \.self) { q in
                Button { Task { await tutor.send(q) } } label: {
                    Text(q).font(.callout).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14).padding(.vertical, 11)
                        .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 13))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct MessageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    let message: Tutor.Message

    var body: some View {
        switch message.kind {
        case .question(let q):
            Text(q).font(.callout.weight(.medium))
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color.primary.opacity(0.08), in: .rect(cornerRadius: 16))
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .answer(let a): answer(a)
        case .failed(_, let why):
            VStack(alignment: .leading, spacing: 10) {
                Text(why).font(.callout)
                Button(tr("Try again")) { app.tutor.retry(message) }.buttonStyle(QuietButton(wide: false))
            }
        case .wall:
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("You've used your free questions")).font(.headline)
                Text(tr("Pro answers up to {0} a day, and opens every quiz.", app.atlas.rules.proQuestionsPerDay)).font(.callout).foregroundStyle(Theme.quiet)
                Button(tr("See Pro")) { app.proPage = .questions }.buttonStyle(PrimaryButton())
                if !app.tutor.signedIn { Button(tr("I have a Humanome account")) { app.signIn = true }.font(.subheadline) }
            }
        }
    }

    private func answer(_ a: Tutor.Answer) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(a.text).font(.callout).lineSpacing(4).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            let organs = a.highlight.compactMap { id in app.atlas.affects[id].map { (id, $0.label) } }
            if !organs.isEmpty {
                Wrap(gap: 7) {
                    ForEach(organs, id: \.0) { id, label in
                        Button { app.explore.light(affects: [id]) } label: { Label(label, systemImage: "scope") }
                    }
                }
                .buttonStyle(QuietButton(wide: false))
            }
            ForEach(followUps(a), id: \.self) { s in
                Button { follow(s) } label: {
                    HStack { Text(title(s)).multilineTextAlignment(.leading); Spacer(); Image(systemName: "arrow.right").font(.footnote) }.contentShape(.rect)
                }
                .font(.callout)
                .buttonStyle(.plain)
                .foregroundStyle(Theme.brand)
            }
            if !a.urgent {
                HStack(spacing: 12) {
                    Text(tr("AI answer, for learning only")).foregroundStyle(Theme.quiet)
                    Button(tr("Report")) { openURL(Links.mail(subject: tr("A problem with an answer in the app"), body: "\n\n---\n\(a.text)")) }.underline()
                }
                .font(.footnote)
                .foregroundStyle(Theme.quiet)
            }
        }
    }

    /// The follow-ups this app can open: a condition it holds, or a part of the body.
    private func followUps(_ a: Tutor.Answer) -> [Tutor.Suggestion] {
        a.suggestions.filter { s in
            switch s.kind {
            case "condition": app.atlas.conditions.contains { $0.id == s.id }
            case "organ": (app.atlas.partIndex[s.id] != nil || app.atlas.affects[s.id] != nil) && a.highlight != [s.id]
            default: false
            }
        }
    }

    /// The service names its follow-ups in English; in another language the app's own name for the same thing is shown.
    private func title(_ s: Tutor.Suggestion) -> String {
        guard Words.current != nil else { return s.label }
        return app.atlas.conditions.first { $0.id == s.id }?.n ?? app.atlas.affects[s.id]?.label ?? app.atlas.part(s.id)?.l ?? s.label
    }

    private func follow(_ s: Tutor.Suggestion) {
        if s.kind == "condition", let c = app.atlas.conditions.first(where: { $0.id == s.id }) {
            Task { await app.tutor.send(tr("What happens in the body with {0}?", Words.inside(c.n))) }
        } else if let i = app.atlas.partIndex[s.id] {
            app.show(part: i)
        } else {
            app.explore.light(affects: [s.id])
        }
    }
}

/// Asked once, before the first question leaves the device.
struct ConsentView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(tr("Before your first question")).font(.title2.weight(.semibold)).padding(.top, 10)
                point(tr("Your question is sent to Humanome and answered by an AI model, Claude, made by Anthropic. The part you have open is sent with it."))
                point(tr("Please leave out names and personal health details."))
                point(tr("Answers are for learning. They can be wrong and are not medical advice. For your own health, ask a clinician."))
                Link(tr("Read the privacy policy"), destination: Links.privacy).font(.callout)
                Button(tr("Agree and ask")) { app.tutor.agree(); dismiss() }.buttonStyle(PrimaryButton()).accessibilityIdentifier("agree")
                Button(tr("Not now")) { app.tutor.awaitingConsent = nil; dismiss() }.buttonStyle(QuietButton())
            }
            .padding(24)
        }
        .presentationDetents([.medium, .large])
    }

    private func point(_ text: String) -> some View {
        Text(text).font(.body).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
    }
}
