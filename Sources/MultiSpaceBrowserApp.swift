import SwiftUI

@main
struct MultiSpaceBrowserApp: App {
    @StateObject private var spaceStore = SpaceStore()
    @StateObject private var sessionManager = WebSessionManager()
    @StateObject private var securityManager = AppSecurityManager()
    @StateObject private var downloadManager = DownloadManager()

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(spaceStore)
                .environmentObject(sessionManager)
                .environmentObject(securityManager)
                .environmentObject(downloadManager)
        }
    }
}

private struct RootContainerView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager
    @EnvironmentObject private var securityManager: AppSecurityManager
    @EnvironmentObject private var downloadManager: DownloadManager

    @State private var activeSpaceID: UUID?
    @State private var showManagerSheet = false

    var body: some View {
        ZStack {
            Group {
                if spaceStore.spaces.isEmpty {
                    SpaceListView(activeSpaceID: $activeSpaceID, isSheet: false)
                } else {
                    SpaceBrowserView(activeSpaceID: $activeSpaceID) {
                        showManagerSheet = true
                    }
                }
            }
            .blur(radius: shouldShowPrivacyBlur ? 18 : 0)

            if shouldShowPrivacyBlur && !securityManager.isLocked {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .ignoresSafeArea()
            }

            if securityManager.isLocked {
                LockScreenOverlay()
                    .transition(.opacity)
            }
        }
        .onAppear {
            sessionManager.downloadManager = downloadManager
            syncActiveSpace()
        }
        .onChange(of: spaceStore.spaces) { _, _ in
            syncActiveSpace()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                securityManager.lockIfNeeded()
            }
        }
        .sheet(isPresented: $showManagerSheet) {
            SpaceListView(activeSpaceID: $activeSpaceID, isSheet: true)
        }
    }

    private var shouldShowPrivacyBlur: Bool {
        securityManager.isLockEnabled && (scenePhase != .active || securityManager.isLocked)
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
