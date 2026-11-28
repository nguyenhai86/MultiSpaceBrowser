import SwiftUI

@main
struct MultiSpaceBrowserApp: App {
    @StateObject private var spaceStore = SpaceStore()
    @StateObject private var sessionManager = WebSessionManager()

    var body: some Scene {
        WindowGroup {
            SpaceListView()
                .environmentObject(spaceStore)
                .environmentObject(sessionManager)
        }
    }
}
