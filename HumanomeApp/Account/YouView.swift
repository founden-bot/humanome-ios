import SwiftUI

/// Pro, the account, and everything the app owes its reader: sources, privacy, terms, help.
struct YouView: View {
    @Environment(AppModel.self) private var app
    @State private var erasing = false
    @State private var agreed = UserDefaults.standard.bool(forKey: Tutor.consentKey)

    var body: some View {
        NavigationStack {
            List {
                Section { pro }.listRowInsets(.init()).listRowBackground(Color.clear)
                Section(tr("Humanome account")) {
                    if app.tutor.signedIn {
                        Text(tr("Signed in"))
                        Button(tr("Sign out")) {
                            Task {
                                _ = try? await Site.send("POST", "/api/auth/sign-out", body: [:])
                                Site.forgetCookies()
                                app.pro.web = false
                                await app.tutor.refresh()
                            }
                        }
                    } else {
                        Button(tr("Sign in")) { app.signIn = true }
                    }
                }
                .listRowBackground(Theme.card)
                Section {
                    Toggle(tr("Tutor questions"), isOn: $agreed).tint(Theme.brandFill)
                        .onChange(of: agreed) { _, on in UserDefaults.standard.set(on, forKey: Tutor.consentKey) }
                    Button(tr("Erase my study history"), role: .destructive) { erasing = true }.disabled(app.log.saved.answered == 0)
                } header: { Text(tr("Your data")) } footer: {
                    Text(tr("Questions go to Humanome and are answered by Claude, an AI model made by Anthropic. Scores and study days stay on this device."))
                }
                .listRowBackground(Theme.card)
                Section(tr("About")) {
                    NavigationLink(tr("Sources and credits")) { SourcesView() }
                    Link(tr("Help"), destination: Links.support)
                    Link(tr("Privacy policy"), destination: Links.privacy)
                    Link(tr("Terms of use"), destination: Links.terms)
                    Link(tr("Medical disclaimer"), destination: Links.disclaimer)
                    LabeledContent(tr("Version"), value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                }
                .listRowBackground(Theme.card)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.page)
            .foregroundStyle(.primary)
            .navigationTitle(tr("You"))
            .onAppear { agreed = app.tutor.agreed }
            .confirmationDialog(tr("Erase your scores, misses and study days from this device?"), isPresented: $erasing, titleVisibility: .visible) {
                Button(tr("Erase"), role: .destructive) { app.log.erase() }
            }
        }
    }

    @ViewBuilder private var pro: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(app.pro.isOn ? tr("You have Pro") : tr("Humanome Pro")).font(.title3.weight(.semibold))
                Text(app.pro.isOn ? app.pro.status : tr("Every quiz and level, {0} tutor questions a day, no limit on parts.", app.atlas.rules.proQuestionsPerDay))
                    .font(.callout).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
            }
            if app.pro.store { ManageButton() } else if !app.pro.isOn {
                Button(tr("See Pro")) { app.proPage = .plain }.buttonStyle(PrimaryButton()).accessibilityIdentifier("see-pro")
            }
        }
        .card(padding: 18)
    }
}

/// Where the body and the words come from, with the licences they carry.
struct SourcesView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        List {
            source(tr("The 3D body"), tr("Z-Anatomy, an open atlas of human anatomy, built on BodyParts3D by the Database Center for Life Science in Japan. Used under CC BY-SA 4.0. Humanome changed its colors, compressed its geometry and grouped its parts."), "z-anatomy.com\ncreativecommons.org/licenses/by-sa/4.0")
            source(tr("Descriptions of parts"), tr("Opening text of English Wikipedia articles, under CC BY-SA 4.0, shortened. Each part links to its page on humanome.co, which names the article."), "en.wikipedia.org")
            source(tr("Quizzes and conditions"), tr("Written by Humanome."), nil)
            source(tr("The tutor"), tr("Answers are written by Claude, an AI model made by Anthropic. They can be wrong."), nil)
            Section { Text(tr("Humanome is for learning. It is not a medical device and does not diagnose or treat. For your own health, ask a clinician.")).font(.callout) }
        }
        .navigationTitle(tr("Sources and credits"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func source(_ title: String, _ text: String, _ address: String?) -> some View {
        Section(title) {
            Text(text).font(.callout)
            if let address { Text(address).font(.footnote).foregroundStyle(Theme.quiet).textSelection(.enabled) }
        }
    }
}
