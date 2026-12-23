import SwiftUI

/// For people who already have an account on humanome.co: it brings the Pro they hold there into the app.
struct SignInView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var working = false
    @State private var problem: String?
    @FocusState private var field: Field?
    private enum Field { case email, password }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(tr("Email"), text: $email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($field, equals: .email).submitLabel(.next).onSubmit { field = .password }
                    SecureField(tr("Password"), text: $password).textContentType(.password)
                        .focused($field, equals: .password).submitLabel(.go).onSubmit { Task { await go() } }
                } footer: {
                    if let problem { Text(problem).foregroundStyle(Theme.wrong) } else { Text(tr("Use the account you have on humanome.co. If it has Pro, Pro opens here too.")) }
                }
                Section {
                    Button { Task { await go() } } label: {
                        HStack { Spacer(); if working { ProgressView().tint(.white) } else { Text(tr("Sign in")).font(.headline).foregroundStyle(.white) }; Spacer() }
                    }
                    .disabled(working || !email.contains("@") || password.isEmpty)
                    .listRowBackground(Theme.brandFill.opacity(working || !email.contains("@") || password.isEmpty ? 0.4 : 1))
                }
                Link(tr("Forgot your password?"), destination: Links.forgot)
            }
            .navigationTitle(tr("Sign in"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { dismiss() } } }
            .onAppear { field = .email }
        }
        .presentationDetents([.large])
    }

    private func go() async {
        guard !working, email.contains("@"), !password.isEmpty else { return }
        working = true
        defer { working = false }
        problem = nil
        do {
            let (status, _) = try await Site.send("POST", "/api/auth/sign-in/email", body: ["email": email.trimmingCharacters(in: .whitespaces), "password": password])
            switch status {
            case 200:
                await app.tutor.refresh()
                guard app.tutor.signedIn else {
                    problem = tr("Signing in didn't work just now. Please try again.")
                    return
                }
                password = ""
                dismiss()
            case 401: problem = tr("That email and password don't match an account.")
            case 403: problem = tr("Confirm your email first, with the link we sent you.")
            case 429: problem = tr("Too many tries. Wait a minute, then try again.")
            default: problem = tr("Signing in didn't work just now. Please try again.")
            }
        } catch {
            problem = tr("No connection. Please try again when you're online.")
        }
    }
}
