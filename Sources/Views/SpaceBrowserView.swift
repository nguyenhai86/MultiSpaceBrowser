import SwiftUI
import UIKit
import WebKit

struct SpaceBrowserView: View {
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager
    @EnvironmentObject private var downloadManager: DownloadManager

    @Binding var activeSpaceID: UUID?
    let onOpenManager: () -> Void

    var body: some View {
        if let activeID = activeSpaceID, let space = spaceStore.space(with: activeID) {
            let session = sessionManager.session(for: space, downloadManager: downloadManager) { newURL in
                spaceStore.updateLastURL(for: space.id, url: newURL)
            }
            let viewID = "\(space.id.uuidString)-\(sessionManager.sessionRevision)"
            SpaceBrowserContentView(
                space: space,
                session: session,
                viewID: viewID,
                activeSpaceID: $activeSpaceID,
                onOpenManager: onOpenManager
            )
            .id(viewID)
        } else {
            Color(.systemBackground)
        }
    }
}

private struct SpaceBrowserContentView: View {
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager
    @EnvironmentObject private var downloadManager: DownloadManager

    let space: WebSpace
    @ObservedObject var session: SpaceWebSession
    let viewID: String
    @Binding var activeSpaceID: UUID?
    let onOpenManager: () -> Void

    @State private var showClearAlert = false
    @State private var showEditSheet = false
    @State private var showGoToURLSheet = false
    @State private var showDownloadsSheet = false
    @State private var sharePayload: ShareSheetPayload?
    @State private var isBottomBarHidden = false
    @State private var toastMessage: String?
    @State private var toastActionTitle: String?
    @State private var toastAction: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            if session.isLoading {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(space.accentColor)
                        .frame(width: proxy.size.width * max(0.08, session.estimatedProgress), height: 2.5)
                        .animation(.easeInOut(duration: 0.2), value: session.estimatedProgress)
                }
                .frame(height: 2.5)
            }

            ZStack(alignment: .bottom) {
                WebViewContainer(webView: session.webView)
                    .id(viewID)

                if let errorMessage = session.loadError {
                    errorOverlay(message: errorMessage)
                }

                if isBottomBarHidden {
                    HStack {
                        Spacer()
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isBottomBarHidden = false
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "chevron.up")
                                    .font(.caption.weight(.bold))
                                Text(space.name)
                                    .font(.caption2.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(.black.opacity(0.72)))
                        }
                        .padding(.trailing, 12)
                        .padding(.bottom, 12)
                        .accessibilityLabel("Hiện thanh công cụ")
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                if let toastMessage {
                    HStack(spacing: 10) {
                        Text(toastMessage)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white)
                            .lineLimit(2)

                        if let toastActionTitle, let toastAction {
                            Button(toastActionTitle) {
                                self.toastMessage = nil
                                self.toastActionTitle = nil
                                toastAction()
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.yellow)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(.black.opacity(0.82)))
                    .padding(.horizontal, 16)
                    .padding(.bottom, isBottomBarHidden ? 52 : 12)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }

            if !isBottomBarHidden {
                Divider()
                quickSwitcherBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background(Color(.systemBackground))
        .onChange(of: downloadManager.latestEvent) { _, event in
            guard let event else { return }
            if event.fileURL != nil {
                showToast(event.message, actionTitle: "Xem") {
                    showDownloadsSheet = true
                }
            } else {
                showToast(event.message)
            }
        }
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
            SpaceEditorSheet(existingSpace: space) { draft in
                let normalizedURL = URLHelper.normalize(draft.homeURL)
                let urlChanged = normalizedURL != space.homeURL
                let proxyChanged = draft.proxy != space.proxy
                var updated = space
                let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
                updated.name = trimmedName.isEmpty ? space.name : trimmedName
                updated.homeURL = normalizedURL
                if urlChanged {
                    updated.lastURL = nil
                }
                updated.colorKey = draft.colorKey
                updated.iconName = draft.iconName
                updated.useDesktopMode = draft.useDesktopMode
                updated.note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
                updated.pageZoom = WebSpace.clampedZoom(draft.pageZoom)
                updated.autoRefreshInterval = max(0, draft.autoRefreshInterval)
                updated.proxy = draft.proxy
                spaceStore.updateSpace(updated)
                sessionManager.syncUpdatedSpace(
                    updated,
                    homeURLChanged: urlChanged,
                    proxyChanged: proxyChanged
                )
                if proxyChanged {
                    showToast(updated.proxy.isEnabled ? "Đã áp dụng Proxy mới" : "Đã tắt Proxy")
                }
            }
        }
        .sheet(isPresented: $showGoToURLSheet) {
            GoToURLSheet(
                currentURL: session.currentURLString,
                homeURL: space.homeURL,
                onNavigate: { targetURL in
                    session.load(urlString: targetURL)
                },
                onSetAsHomeURL: { targetURL in
                    let normalized = URLHelper.normalize(targetURL)
                    var updated = space
                    updated.homeURL = normalized
                    spaceStore.updateSpace(updated)
                    session.load(urlString: normalized)
                    showToast("Đã đặt làm trang gốc")
                }
            )
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showDownloadsSheet) {
            DownloadsSheet()
        }
        .sheet(item: $sharePayload) { payload in
            ActivityView(activityItems: payload.items)
                .presentationDetents([.medium, .large])
        }
        .sheet(
            isPresented: Binding(
                get: { session.popupWebView != nil },
                set: { isPresented in
                    if !isPresented {
                        session.closePopup()
                    }
                }
            )
        ) {
            if let popup = session.popupWebView {
                PopupWebViewSheet(
                    webView: popup,
                    title: session.popupTitle,
                    onOpenInMain: { session.openPopupInMainTab() },
                    onClose: { session.closePopup() }
                )
            }
        }
    }

    private func errorOverlay(message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)

            Text("Không thể tải trang")
                .font(.headline)

            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            HStack(spacing: 12) {
                Button {
                    session.reload()
                } label: {
                    Label("Thử lại", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)

                Button {
                    session.load(urlString: space.homeURL)
                } label: {
                    Label("Về trang gốc", systemImage: "house")
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }

    private var quickSwitcherBar: some View {
        HStack(spacing: 6) {
            Button(action: onOpenManager) {
                Image(systemName: "square.grid.2x2")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(Color(.secondarySystemFill), in: Circle())
            }
            .accessibilityLabel("Quản lý phân vùng")

            navigationButtons

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(spaceStore.spaces) { item in
                            let isSelected = item.id == space.id
                            Button {
                                activeSpaceID = item.id
                                spaceStore.lastActiveSpaceID = item.id
                            } label: {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(isSelected ? Color.white : item.accentColor)
                                        .frame(width: 7, height: 7)

                                    Text(item.name)
                                        .font(.caption.weight(isSelected ? .semibold : .medium))
                                        .lineLimit(1)

                                    if item.proxy.isEnabled {
                                        Image(systemName: "network")
                                            .font(.system(size: 9, weight: .semibold))
                                            .opacity(isSelected ? 0.9 : 0.65)
                                    }

                                    if item.autoRefreshInterval > 0 {
                                        Image(systemName: "timer")
                                            .font(.system(size: 9, weight: .semibold))
                                            .opacity(isSelected ? 0.9 : 0.65)
                                    }
                                }
                                .foregroundStyle(isSelected ? .white : .primary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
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

            optionsMenu
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private var navigationButtons: some View {
        HStack(spacing: 0) {
            Menu {
                ForEach(session.backListItems) { item in
                    Button {
                        session.go(to: item.item)
                    } label: {
                        Text(item.displayTitle)
                            .lineLimit(1)
                    }
                }
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(session.canGoBack ? Color.primary : Color.secondary.opacity(0.35))
                    .frame(width: 30, height: 32)
                    .contentShape(Rectangle())
            } primaryAction: {
                session.goBack()
            }
            .disabled(!session.canGoBack)
            .accessibilityLabel("Lùi trang")

            Divider()
                .frame(height: 14)

            Menu {
                ForEach(session.forwardListItems) { item in
                    Button {
                        session.go(to: item.item)
                    } label: {
                        Text(item.displayTitle)
                            .lineLimit(1)
                    }
                }
            } label: {
                Image(systemName: "chevron.forward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(session.canGoForward ? Color.primary : Color.secondary.opacity(0.35))
                    .frame(width: 30, height: 32)
                    .contentShape(Rectangle())
            } primaryAction: {
                session.goForward()
            }
            .disabled(!session.canGoForward)
            .accessibilityLabel("Tiến trang")
        }
        .background(Color(.secondarySystemFill), in: Capsule())
    }

    private var optionsMenu: some View {
        let bgCount = sessionManager.backgroundLoadedCount(excluding: space.id)

        return Menu {
            Section {
                Button {
                    session.reloadOrStop()
                } label: {
                    Label(
                        session.isLoading ? "Dừng tải" : "Tải lại trang",
                        systemImage: session.isLoading ? "xmark" : "arrow.clockwise"
                    )
                }

                Button {
                    session.load(urlString: space.homeURL)
                } label: {
                    Label("Về trang gốc", systemImage: "house")
                }

                Button {
                    showGoToURLSheet = true
                } label: {
                    Label("Đi tới URL / Tìm kiếm", systemImage: "magnifyingglass")
                }

                Button {
                    UIPasteboard.general.string = session.currentURLString
                    showToast("Đã sao chép liên kết")
                } label: {
                    Label("Sao chép liên kết hiện tại", systemImage: "doc.on.doc")
                }

                Button {
                    if let url = URL(string: session.currentURLString) {
                        sharePayload = ShareSheetPayload(items: [url])
                    } else {
                        sharePayload = ShareSheetPayload(items: [session.currentURLString])
                    }
                } label: {
                    Label("Chia sẻ trang", systemImage: "square.and.arrow.up")
                }

                Button {
                    if let url = URL(string: session.currentURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("Mở bằng Safari", systemImage: "safari")
                }
            }

            Section {
                Menu {
                    Button {
                        var updated = space
                        updated.useDesktopMode.toggle()
                        spaceStore.updateSpace(updated)
                        session.setDesktopMode(updated.useDesktopMode, reload: true)
                        showToast(updated.useDesktopMode ? "Chế độ Máy tính" : "Chế độ Di động")
                    } label: {
                        Label(
                            space.useDesktopMode ? "Chuyển sang Di động" : "Chuyển sang Máy tính",
                            systemImage: space.useDesktopMode ? "iphone" : "desktopcomputer"
                        )
                    }

                    Menu {
                        ForEach(WebSpace.zoomOptions, id: \.self) { zoom in
                            Button {
                                var updated = space
                                updated.pageZoom = zoom
                                spaceStore.updateSpace(updated)
                                session.setPageZoom(zoom)
                                showToast("Phóng to \(Int((zoom * 100).rounded()))%")
                            } label: {
                                let label = "\(Int((zoom * 100).rounded()))%"
                                if abs(space.pageZoom - zoom) < 0.01 {
                                    Label(label, systemImage: "checkmark")
                                } else {
                                    Text(label)
                                }
                            }
                        }
                    } label: {
                        Label("Độ phóng to (\(space.zoomPercentageText))", systemImage: "textformat.size")
                    }

                    Menu {
                        ForEach(WebSpace.autoRefreshOptions, id: \.seconds) { option in
                            Button {
                                var updated = space
                                updated.autoRefreshInterval = option.seconds
                                spaceStore.updateSpace(updated)
                                session.setAutoRefreshInterval(option.seconds)
                                showToast(option.seconds == 0 ? "Đã tắt tự động tải lại" : "Tự tải lại mỗi \(option.label)")
                            } label: {
                                if space.autoRefreshInterval == option.seconds {
                                    Label(option.label, systemImage: "checkmark")
                                } else {
                                    Text(option.label)
                                }
                            }
                        }
                    } label: {
                        Label("Tự động tải lại (\(space.autoRefreshLabel))", systemImage: "timer")
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isBottomBarHidden = true
                        }
                    } label: {
                        Label("Ẩn thanh dưới (Toàn màn hình)", systemImage: "arrow.down.right.and.arrow.up.left")
                    }
                } label: {
                    Label("Hiển thị & Tự động", systemImage: "slider.horizontal.3")
                }

                Button {
                    showDownloadsSheet = true
                } label: {
                    let count = downloadManager.items.count
                    Label(
                        count > 0 ? "Tệp đã tải (\(count))" : "Tệp đã tải xuống",
                        systemImage: "arrow.down.circle"
                    )
                }

                Button {
                    let freed = sessionManager.unloadInactiveSessions(except: space.id)
                    if freed > 0 {
                        showToast("Đã giải phóng RAM \(freed) phân vùng nền")
                    } else {
                        showToast("Không có phân vùng nền nào cần đóng")
                    }
                } label: {
                    Label(
                        bgCount > 0 ? "Giải phóng RAM nền (\(bgCount))" : "Giải phóng RAM nền",
                        systemImage: "memorychip"
                    )
                }
            }

            Section {
                Button {
                    showEditSheet = true
                } label: {
                    Label("Sửa phân vùng / Proxy / URL", systemImage: "pencil")
                }

                Button {
                    let cloned = spaceStore.cloneSpace(space)
                    activeSpaceID = cloned.id
                    spaceStore.lastActiveSpaceID = cloned.id
                } label: {
                    Label("Clone phân vùng này", systemImage: "plus.square.on.square")
                }

                Button(role: .destructive) {
                    showClearAlert = true
                } label: {
                    Label("Xóa cookie / Đăng xuất", systemImage: "trash")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .background(Color(.secondarySystemFill), in: Circle())
        }
        .accessibilityLabel("Tùy chọn phân vùng")
    }

    private func showToast(
        _ message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        withAnimation {
            toastMessage = message
            toastActionTitle = actionTitle
            toastAction = action
        }
        Task {
            try? await Task.sleep(for: .seconds(actionTitle == nil ? 2.0 : 3.5))
            withAnimation {
                if toastMessage == message {
                    toastMessage = nil
                    toastActionTitle = nil
                    toastAction = nil
                }
            }
        }
    }
}

private struct GoToURLSheet: View {
    @Environment(\.dismiss) private var dismiss

    let currentURL: String
    let homeURL: String
    let onNavigate: (String) -> Void
    let onSetAsHomeURL: (String) -> Void

    @State private var inputURL: String = ""
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Đi tới trang web hoặc tìm kiếm") {
                    TextField("Nhập URL hoặc từ khóa...", text: $inputURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($isFieldFocused)
                        .onSubmit {
                            submitAndDismiss()
                        }

                    HStack {
                        Button {
                            if let pasted = UIPasteboard.general.string, !pasted.isEmpty {
                                inputURL = pasted
                                submitAndDismiss()
                            }
                        } label: {
                            Label("Dán & Đi", systemImage: "doc.on.clipboard")
                                .font(.subheadline)
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        Button {
                            UIPasteboard.general.string = currentURL
                        } label: {
                            Label("Chép link hiện tại", systemImage: "doc.on.doc")
                                .font(.subheadline)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    Button {
                        let target = inputURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !target.isEmpty else { return }
                        onSetAsHomeURL(target)
                        dismiss()
                    } label: {
                        Label("Đi tới & Đặt làm trang gốc", systemImage: "house.fill")
                    }
                    .disabled(inputURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } footer: {
                    Text("Trang gốc hiện tại: \(homeURL)")
                        .lineLimit(2)
                }
            }
            .navigationTitle("Đi tới URL")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đi") {
                        submitAndDismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(inputURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                inputURL = currentURL
                isFieldFocused = true
            }
        }
    }

    private func submitAndDismiss() {
        let target = inputURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return }
        onNavigate(target)
        dismiss()
    }
}

private struct PopupWebViewSheet: View {
    let webView: WKWebView
    let title: String
    let onOpenInMain: () -> Void
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            WebViewContainer(webView: webView)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title.isEmpty ? "Cửa sổ mở thêm" : title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Đóng") {
                            onClose()
                        }
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            onOpenInMain()
                        } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                        }
                        .accessibilityLabel("Mở trong phân vùng chính")
                    }
                }
        }
    }
}
