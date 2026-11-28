import SwiftUI

@main
struct MultiSpaceBrowserApp: App {
    @StateObject private var spaceStore = SpaceStore()
    @StateObject private var sessionManager = WebSessionManager()

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(spaceStore)
                .environmentObject(sessionManager)
        }
    }
}

private struct RootContainerView: View {
    @EnvironmentObject private var spaceStore: SpaceStore
    @State private var activeSpaceID: UUID?
    @State private var showManagerSheet = false

    var body: some View {
        Group {
            if spaceStore.spaces.isEmpty {
                SpaceListView(activeSpaceID: $activeSpaceID, isSheet: false)
            } else {
                SpaceBrowserView(activeSpaceID: $activeSpaceID) {
                    showManagerSheet = true
                }
            }
        }
        .onAppear {
            syncActiveSpace()
        }
        .onChange(of: spaceStore.spaces) { _, _ in
            syncActiveSpace()
        }
        .sheet(isPresented: $showManagerSheet) {
            SpaceListView(activeSpaceID: $activeSpaceID, isSheet: true)
        }
    }

    private func syncActiveSpace() {
        if let activeSpaceID, spaceStore.space(with: activeSpaceID) != nil {
            return
        }
        if let lastID = spaceStore.lastActiveSpaceID, spaceStore.space(with: lastID) != nil {
            activeSpaceID = lastID
        } else {
            activeSpaceID = spaceStore.spaces.first?.id
            spaceStore.lastActiveSpaceID = activeSpaceID
        }
    }
}
