import Observation
import SwiftUI

/// The tutor: questions go to Humanome's own service, which answers with text and the organs to light on the body.
@MainActor
@Observable
final class Tutor {
    struct Suggestion: Hashable {
        let kind: String
        let id: String
        let label: String
    }

    struct Answer {
        let text: String
        let highlight: [String]
        let suggestions: [Suggestion]
        let urgent: Bool
    }

    struct Message: Identifiable {
        enum Kind {
            case question(String)
            case answer(Answer)
            /// It could not be answered: the question stays, to send again.
            case failed(String, why: String)
            /// The free questions are used.
            case wall(String)
        }
        let id = UUID()
        let kind: Kind
    }

    private(set) var messages: [Message] = []
    private(set) var thinking = false
    /// Questions left, as the service last said; nil before the first read.
    private(set) var left: Int?
    private(set) var signedIn = false
    var isOpen = false
    /// A question typed before the person has agreed to how questions are answered.
    var awaitingConsent: Pending?

    struct Pending: Identifiable {
        let id = UUID()
        let question: String
        let part: Atlas.Part?
    }

    @ObservationIgnored var onAnswer: (Answer) -> Void = { _ in }
    @ObservationIgnored var onAllowance: (_ webPro: Bool) -> Void = { _ in }
    @ObservationIgnored private var history: [(role: String, content: String)] = []

    static let consentKey = "ask.agreed"
    var agreed: Bool { UserDefaults.standard.bool(forKey: Self.consentKey) }

    func agree() {
        UserDefaults.standard.set(true, forKey: Self.consentKey)
        guard let p = awaitingConsent else { return }
        awaitingConsent = nil
        Task { await send(p.question, part: p.part) }
    }

    func send(_ raw: String, part: Atlas.Part? = nil) async {
        let question = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        guard question.count >= 2, !thinking else { return }
        guard agreed else {
            awaitingConsent = Pending(question: question, part: part)
            return
        }
        isOpen = true
        thinking = true
        defer { thinking = false }
        messages.append(Message(kind: .question(question)))

        var body: [String: Any] = ["question": question, "history": history.suffix(6).map { ["role": $0.role, "content": $0.content] }]
        if let part {
            body["contextPartKey"] = part.k
            body["contextPartSystem"] = part.s
            body["contextPartLabel"] = part.l
        }
        do {
            let (status, data) = try await Site.send("POST", "/api/ask", body: body)
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            read(credits: json["credits"])
            if status == 402 {
                messages.append(Message(kind: json["proCapReached"] as? Bool == true
                        ? .failed(question, why: tr("You've reached today's question limit. It starts fresh tomorrow."))
                        : .wall(question)))
                return
            }
            if status == 429 {
                messages.append(Message(kind: .failed(question, why: tr("That was a lot of questions at once. Give it a minute, then send it again."))))
                return
            }
            guard let r = json["result"] as? [String: Any], let text = r["answer"] as? String, !text.isEmpty else {
                messages.append(Message(kind: .failed(question, why: tr("The tutor couldn't answer just now."))))
                return
            }
            let suggestions = (r["suggestions"] as? [[String: Any]] ?? []).compactMap { s -> Suggestion? in
                guard let kind = s["kind"] as? String, let id = s["id"] as? String, let label = s["label"] as? String else { return nil }
                return Suggestion(kind: kind, id: id, label: label)
            }
            let answer = Answer(text: text, highlight: r["highlight"] as? [String] ?? [], suggestions: suggestions, urgent: r["urgent"] as? Bool ?? false)
            history.append(("user", question))
            history.append(("assistant", String(text.prefix(1500))))
            messages.append(Message(kind: .answer(answer)))
            onAnswer(answer)
        } catch {
            messages.append(Message(kind: .failed(question, why: tr("No connection. The body and quizzes work offline; the tutor needs the internet."))))
        }
    }

    func retry(_ message: Message) {
        guard case .failed(let q, _) = message.kind else { return }
        messages.removeAll { $0.id == message.id }
        if case .question = messages.last?.kind { messages.removeLast() }
        Task { await send(q) }
    }

    func startOver() {
        messages = []
        history = []
    }

    /// Reads the allowance and, for someone signed in, whether their account has Pro.
    func refresh() async {
        guard let (status, data) = try? await Site.send("GET", "/api/chat-credits"), status == 200,
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        read(credits: json)
    }

    private func read(credits: Any?) {
        guard let c = credits as? [String: Any] else { return }
        if let n = c["remaining"] as? Int { left = n }
        if let a = c["authed"] as? Bool { signedIn = a }
        if let p = c["pro"] as? [String: Any], let active = p["active"] as? Bool { onAllowance(active && signedIn) } else if !signedIn { onAllowance(false) }
    }
}
