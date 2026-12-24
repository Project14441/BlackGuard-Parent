import SwiftUI
import FirebaseCore
import FirebaseAuth

@main
struct BlackGuardApp: App {
    @StateObject private var session = SessionStore()

    init() {
        FirebaseApp.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .preferredColorScheme(.dark)
                .task { await session.signInIfNeeded() }
        }
    }
}
