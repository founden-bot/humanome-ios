import StoreKit
import SwiftUI

/// What Pro opens, what it costs, and how it ends.
struct ProView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.purchase) private var purchase
    let reason: ProReason
    @State private var chosen = Pro.yearly
    @State private var note: String?
    @State private var restoring = false

    private var pro: Pro { app.pro }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("Humanome Pro")).font(.largeTitle.weight(.semibold))
                        Text(lead).font(.body).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: 13) {
                        gain(tr("All {0} quizzes, {1} structures", app.atlas.sets.count, app.atlas.rules.quizStructures.formatted()))
                        gain(tr("Find it and Describe it, like a real lab practical"))
                        gain(tr("Up to {0} tutor questions a day", app.atlas.rules.proQuestionsPerDay))
                        gain(tr("Every part of the body, with no monthly limit"))
                    }
                    if pro.isOn { owned } else { plans }
                }
                .padding(22)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.page)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { dismiss() } } }
        }
        .task { if pro.products.isEmpty { await pro.load() } }
        .onChange(of: pro.isOn) { _, on in if on { Task { await app.tutor.refresh() } } }
    }

    private var lead: String {
        switch reason {
        case .parts: tr("You've opened {0} parts in the last {1} days, which is what the free app holds.", app.atlas.rules.freeParts, app.atlas.rules.windowDays)
        case .questions: tr("You've used your free questions.")
        case .level("find"): tr("Find it asks you to tap the structure yourself.")
        case .level("describe"): tr("Describe it gives you the function, and you name the structure.")
        case .quizzes, .level: tr("The full quiz is part of Pro.")
        case .plain: tr("For the course, the lab practical and the exam.")
        }
    }

    private func gain(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "checkmark").font(.subheadline.weight(.bold)).foregroundStyle(Theme.brand)
            Text(text).font(.body).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Buying

    @ViewBuilder private var plans: some View {
        if let year = pro.year, let month = pro.month {
            VStack(spacing: 10) {
                plan(year, tr("Yearly"), tr("{0} a year", year.displayPrice), detail: perMonth(year), saves: saving(year, month))
                plan(month, tr("Monthly"), tr("{0} a month", month.displayPrice), detail: nil, saves: nil)
            }
            VStack(spacing: 12) {
                Button {
                    Task { await buy(chosen == Pro.yearly ? year : month) }
                } label: {
                    if pro.buying != nil { ProgressView().tint(.white) } else { Text(tr("Subscribe for {0}", chosen == Pro.yearly ? tr("{0} a year", year.displayPrice) : tr("{0} a month", month.displayPrice))) }
                }
                .buttonStyle(PrimaryButton())
                .disabled(pro.buying != nil)
                .accessibilityIdentifier("subscribe")
                if let note { Text(note).font(.callout).multilineTextAlignment(.center) }
                Text(tr("Renews automatically at the same price until you cancel. Cancel any time in your App Store settings, at least a day before it renews."))
                    .font(.footnote).foregroundStyle(Theme.quiet).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        } else if pro.loadFailed {
            VStack(alignment: .leading, spacing: 12) {
                Text(tr("The App Store didn't answer. Check your connection and try again.")).font(.callout)
                Button(tr("Try again")) { Task { await pro.load() } }.buttonStyle(QuietButton())
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 150)
        }
        footer
    }

    private var footer: some View {
        VStack(spacing: 14) {
            HStack(spacing: 22) {
                Button(restoring ? tr("Restoring") : tr("Restore purchase")) {
                    restoring = true
                    Task {
                        note = await pro.restore() ? nil : tr("No Pro purchase was found on this Apple account.")
                        restoring = false
                    }
                }
                .disabled(restoring)
                if !app.tutor.signedIn { Button(tr("Sign in")) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { app.signIn = true } } }
            }
            .font(.subheadline)
            HStack(spacing: 22) {
                Link(tr("Terms of use"), destination: Links.terms)
                Link(tr("Privacy policy"), destination: Links.privacy)
            }
            .font(.footnote)
            .foregroundStyle(Theme.quiet)
        }
        .frame(maxWidth: .infinity)
    }

    private func plan(_ p: Product, _ title: String, _ price: String, detail: String?, saves: String?) -> some View {
        let on = chosen == p.id
        return Button { chosen = p.id } label: {
            HStack(spacing: 14) {
                Image(systemName: on ? "largecircle.fill.circle" : "circle").font(.title3).foregroundStyle(on ? Theme.brand : Theme.quiet)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(price).font(.callout)
                    if let detail { Text(detail).font(.footnote).foregroundStyle(Theme.quiet) }
                }
                Spacer(minLength: 6)
                if let saves { Text(saves).font(.footnote.weight(.semibold)).foregroundStyle(Theme.right) }
            }
            .padding(16)
            .background(Theme.card, in: .rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).stroke(on ? Theme.brand : Theme.line, lineWidth: on ? 2 : 1) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func perMonth(_ year: Product) -> String { tr("{0} a month, billed once a year", (year.price / 12).formatted(year.priceFormatStyle)) }

    /// The saving against twelve single months, from the store's own prices.
    private func saving(_ year: Product, _ month: Product) -> String? {
        let whole = month.price * 12
        guard whole > year.price else { return nil }
        let share = NSDecimalNumber(decimal: (whole - year.price) / whole * 100).intValue
        return share >= 5 ? tr("Save {0}%", share) : nil
    }

    private func buy(_ p: Product) async {
        note = nil
        switch await pro.buy(p, with: { try await purchase($0) }) {
        case .done, .cancelled: break
        case .waiting: note = tr("Waiting for approval. Pro opens as soon as it is given.")
        case .failed: note = tr("The purchase didn't go through, and you were not charged. Please try again.")
        }
    }

    // MARK: Already Pro

    private var owned: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("You have Pro")).font(.headline)
            Text(status).font(.callout).foregroundStyle(Theme.quiet)
            if pro.store { ManageButton() }
            Button(tr("Start studying")) { dismiss() }.buttonStyle(PrimaryButton())
        }
        .card(padding: 18)
    }

    private var status: String { pro.status }
}

extension Pro {
    /// One line on the plan held.
    var status: String {
        guard store else { return web ? tr("Through your Humanome account.") : "" }
        let plan = storePlan == Pro.yearly ? tr("Yearly") : tr("Monthly")
        guard let ends = storeEnds else { return tr("{0}, through the App Store.", plan) }
        let day = ends.formatted(date: .long, time: .omitted)
        return renews ? tr("{0}. Renews on {1}.", plan, day) : tr("{0}. Ends on {1}.", plan, day)
    }
}

struct ManageButton: View {
    @State private var managing = false
    var body: some View {
        Button(tr("Manage or cancel")) { managing = true }
            .buttonStyle(QuietButton())
            .manageSubscriptionsSheet(isPresented: $managing)
    }
}
