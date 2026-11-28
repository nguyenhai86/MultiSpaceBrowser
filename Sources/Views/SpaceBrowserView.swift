import SwiftUI

struct SpaceBrowserView: View {
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager

    @Binding var activeSpaceID: UUID?
    let onOpenManager: () -> Void

    var body: some View {
        if let activeID = activeSpaceID, let space = spaceStore.space(with: activeID) {
            let session = sessionManager.session(for: space) { newURL in
                spaceStore.updateLastURL(for: space.id, url: newURL)
            }
            SpaceBrowserContentView(
                space: space,
                session: session,
                activeSpaceID: $activeSpaceID,
                onOpenManager: onOpenManager
            )
            .id(space.id)
        } else {
            Color(.systemBackground)
        }
    }
}

private struct SpaceBrowserContentView: View {
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager

    let space: WebSpace
    @ObservedObject var session: SpaceWebSession
    @Binding var activeSpaceID: UUID?
    let onOpenManager: () -> Void

    @State private var showClearAlert = false
    @State private var showEditSheet = false
    @State private var toastMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            if session.isLoading {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(space.accentColor)
                        .frame(width: proxy.size.width * max(0.08, session.estimatedProgress), height: 2)
                        .animation(.easeInOut(duration: 0.2), value: session.estimatedProgress)
                }
                .frame(height: 2)
            }

            ZStack(alignment: .bottom) {
                WebViewContainer(webView: session.webView)
                    .id(space.id)

                if let toastMessage {
                    Text(toastMessage)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(.black.opacity(0.78)))
                        .padding(.bottom, 12)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }

            Divider()
            quickSwitcherBar
        }
        .background(Color(.systemBackground))
        .alert("Xóa cookie phân vùng?", isPresented: $showClearAlert) {
            Button("Hủy", role: .cancel) {}
            Button("Xóa & Đăng xuất", role: .destructive) {
                Task {
                    await sessionManager.clearData(for: space)
                    spaceStore.resetLastURL(for: space.id)
                    showToast("Đã đăng xuất \(space.name)")
                }
            }
        } message: {
            Text("Xóa toàn bộ cookie và đăng xuất khỏi \"\(space.name)\". Các phân vùng khác không bị ảnh hưởng.")
        }
        .sheet(isPresented: $showEditSheet) {
            SpaceEditorSheet(existingSpace: space) { name, homeURL, colorKey, useDesktopMode in
                let normalizedURL = URLHelper.normalize(homeURL)
                let urlChanged = normalizedURL != space.homeURL
                var updated = space
                updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? space.name : name
                updated.homeURL = normalizedURL
                if urlChanged {
                    updated.lastURL = nil
                }
                updated.colorKey = colorKey
                updated.useDesktopMode = useDesktopMode
                spaceStore.updateSpace(updated)
                sessionManager.syncUpdatedSpace(updated, homeURLChanged: urlChanged)
            }
        }
    }

    private var quickSwitcherBar: some View {
        HStack(spacing: 8) {
            Button(action: onOpenManager) {
                Image(systemName: "square.grid.2x2")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
                    .background(Color(.secondarySystemFill), in: Circle())
            }
            .accessibilityLabel("Quản lý phân vùng")

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(spaceStore.spaces) { item in
                            let isSelected = item.id == space.id
                            Button {
                                activeSpaceID = item.id
                                spaceStore.lastActiveSpaceID = item.id
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(isSelected ? Color.white : item.accentColor)
                                        .frame(width: 7, height: 7)

                                    Text(item.name)
                                        .font(.caption.weight(isSelected ? .semibold : .medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(isSelected ? .white : .primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule().fill(isSelected ? item.accentColor : Color(.secondarySystemFill))
                                )
                            }
                            .buttonStyle(.plain)
                            .id(item.id)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onAppear {
                    proxy.scrollTo(space.id, anchor: .center)
                }
                .onChange(of: space.id) { _, newID in
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(newID, anchor: .center)
                    }
                }
            }

            Menu {
                Button {
                    session.webView.reload()
                } label: {
                    Label("Tải lại trang", systemImage: "arrow.clockwise")
                }

                Button {
                    session.load(urlString: space.homeURL)
                } label: {
                    Label("Về trang gốc", systemImage: "house")
                }

                Button {
                    var updated = space
                    updated.useDesktopMode.toggle()
                    spaceStore.updateSpace(updated)
                    session.setDesktopMode(updated.useDesktopMode, reload: true)
                    showToast(updated.useDesktopMode ? "Chế độ Máy tính" : "Chế độ Di động")
                } label: {
                    Label(
                        space.useDesktopMode ? "Giao diện Di động" : "Giao diện Máy tính",
                        systemImage: space.useDesktopMode ? "iphone" : "desktopcomputer"
                    )
                }

                Button {
                    showEditSheet = true
                } label: {
                    Label("Sửa phân vùng / Đổi URL", systemImage: "pencil")
                }

                Button {
                    let cloned = spaceStore.cloneSpace(space)
                    activeSpaceID = cloned.id
                    spaceStore.lastActiveSpaceID = cloned.id
                } label: {
                    Label("Clone phân vùng này", systemImage: "plus.square.on.square")
                }

                Divider()

                Button(role: .destructive) {
                    showClearAlert = true
                } label: {
                    Label("Xóa cookie / Đăng xuất", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 34, height: 34)
                    .background(Color(.secondarySystemFill), in: Circle())
            }
            .accessibilityLabel("Tùy chọn phân vùng")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.bar)
    }

    private func showToast(_ message: String) {
        withAnimation {
            toastMessage = message
        }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation {
                if toastMessage == message {
                    toastMessage = nil
                }
            }
        }
    }
}
