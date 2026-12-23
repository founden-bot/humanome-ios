import SwiftUI

@main
struct HumanomeApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView().environment(model).tint(Theme.brand)
                #if DEBUG
                .preferredColorScheme(UserDefaults.standard.bool(forKey: "demo.dark") ? .dark : nil)
                #endif
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var app = app
        TabView(selection: $app.tab) {
            ExploreView().tabItem { Label(tr("Body"), systemImage: "figure.stand") }.tag(AppModel.Tab.body)
            PracticeView().tabItem { Label(tr("Practice"), systemImage: "checkmark.circle") }.tag(AppModel.Tab.practice)
            LibraryView().tabItem { Label(tr("Library"), systemImage: "books.vertical") }.tag(AppModel.Tab.library)
            YouView().tabItem { Label(tr("You"), systemImage: "person.crop.circle") }.tag(AppModel.Tab.you)
        }
        .fullScreenCover(item: $app.quiz) { launch in
            QuizScreen(launch: launch, atlas: app.atlas, log: app.log)
        }
        .sheet(item: $app.proPage) { ProView(reason: $0) }
        .sheet(isPresented: $app.signIn) { SignInView() }
        .task { await app.start() }
        .onChange(of: phase) { _, now in
            if now == .active { Task { await app.pro.refresh() } }
        }
    }
}
