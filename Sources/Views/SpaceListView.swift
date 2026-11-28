import SwiftUI

struct SpaceListView: View {
    @EnvironmentObject private var spaceStore: SpaceStore
    @EnvironmentObject private var sessionManager: WebSessionManager

    @State private var activeSpaceID: UUID?
    @State private var showCreateSingle = false
    @State private var showBatchCreate = false
    @State private var editingSpace: WebSpace?
    @State private var clearingSpace: WebSpace?
    @State private var deletingSpace: WebSpace?
    @State private var searchText: String = ""

    private var filteredSpaces: [WebSpace] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return spaceStore.spaces }
        return spaceStore.spaces.filter {
            $0.name.lowercased().contains(query) || $0.effectiveURLString.lowercased().contains(query)
        }
    }

    private var isBrowserPresented: Binding<Bool> {
        Binding(
            get: { activeSpaceID != nil },
            set: { newValue in
                if !newValue {
                    activeSpaceID = nil
                }
            }
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if spaceStore.spaces.isEmpty {
                    emptyStateView
                } else {
                    List {
                        Section {
                            ForEach(filteredSpaces) { space in
                                spaceRow(space)
                            }
                            .onMove { source, destination in
                                if searchText.isEmpty {
                                    spaceStore.moveSpaces(from: source, to: destination)
                                }
                            }
                        } header: {
                            HStack {
                                Text("Phân vùng độc lập (\(spaceStore.spaces.count))")
                                Spacer()
                                if !sessionManager.loadedSpaceIDs.isEmpty {
                                    Text("\(sessionManager.loadedSpaceIDs.count) đang chạy")
                                        .foregroundStyle(.green)
                                }
                            }
                        } footer: {
                            Text("Mỗi phân vùng có vùng lưu trữ cookie và dữ liệu web hoàn toàn tách biệt, tự động nhớ tài khoản cho các lần mở sau.")
                        }
                    }
                    .listStyle(.insetGrouped)
                    .searchable(text: $searchText, prompt: "Tìm phân vùng hoặc trang web")
                }
            }
            .navigationTitle("MultiSpace")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !spaceStore.spaces.isEmpty {
                        EditButton()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showCreateSingle = true
                        } label: {
                            Label("Thêm 1 phân vùng", systemImage: "plus.circle")
                        }

                        Button {
                            showBatchCreate = true
                        } label: {
                            Label("Clone hàng loạt (VD: 5 tài khoản)", systemImage: "square.stack.3d.up.fill")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                }
            }
            .fullScreenCover(isPresented: isBrowserPresented) {
                SpaceBrowserView(activeSpaceID: $activeSpaceID)
            }
            .sheet(isPresented: $showCreateSingle) {
                SpaceEditorSheet(defaultIndex: spaceStore.spaces.count + 1) { name, homeURL, colorKey, iconName, useDesktopMode in
                    let created = spaceStore.addSpace(
                        name: name,
                        homeURL: homeURL,
                        colorKey: colorKey,
                        iconName: iconName,
                        useDesktopMode: useDesktopMode
                    )
                    activeSpaceID = created.id
                }
            }
            .sheet(isPresented: $showBatchCreate) {
                BatchCreateSheet { baseName, homeURL, count, iconName, useDesktopMode in
                    spaceStore.batchAddSpaces(
                        baseName: baseName,
                        homeURL: homeURL,
                        count: count,
                        iconName: iconName,
                        useDesktopMode: useDesktopMode
                    )
                }
            }
            .sheet(item: $editingSpace) { space in
                SpaceEditorSheet(existingSpace: space) { name, homeURL, colorKey, iconName, useDesktopMode in
                    var updated = space
                    updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? space.name : name
                    updated.homeURL = URLHelper.normalize(homeURL)
                    updated.colorKey = colorKey
                    updated.iconName = iconName
                    updated.useDesktopMode = useDesktopMode
                    spaceStore.updateSpace(updated)
                }
            }
            .alert(
                "Xóa dữ liệu đăng nhập?",
                isPresented: Binding(
                    get: { clearingSpace != nil },
                    set: { if !$0 { clearingSpace = nil } }
                ),
                presenting: clearingSpace
            ) { space in
                Button("Hủy", role: .cancel) {}
                Button("Xóa cookie", role: .destructive) {
                    Task {
                        await sessionManager.clearData(for: space)
                        spaceStore.resetLastURL(for: space.id)
                    }
                }
            } message: { space in
                Text("Đăng xuất và xóa toàn bộ cookie của \"\(space.name)\". Phân vùng vẫn được giữ lại.")
            }
            .alert(
                "Xóa hẳn phân vùng?",
                isPresented: Binding(
                    get: { deletingSpace != nil },
                    set: { if !$0 { deletingSpace = nil } }
                ),
                presenting: deletingSpace
            ) { space in
                Button("Hủy", role: .cancel) {}
                Button("Xóa phân vùng", role: .destructive) {
                    if activeSpaceID == space.id {
                        activeSpaceID = nil
                    }
                    spaceStore.deleteSpace(id: space.id, sessionManager: sessionManager)
                }
            } message: { space in
                Text("Phân vùng \"\(space.name)\" cùng toàn bộ dữ liệu đăng nhập của nó sẽ bị xóa vĩnh viễn.")
            }
        }
    }

    private func spaceRow(_ space: WebSpace) -> some View {
        HStack(spacing: 14) {
            Button {
                activeSpaceID = space.id
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(space.accentColor.gradient)
                            .frame(width: 44, height: 44)
                        Image(systemName: space.iconName)
                            .font(.title3)
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(space.name)
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            if sessionManager.isLoaded(space.id) {
                                Circle()
                                    .fill(.green)
                                    .frame(width: 7, height: 7)
                            }

                            if space.useDesktopMode {
                                Text("PC")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color(.tertiarySystemFill), in: Capsule())
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Text(space.displayHost)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    activeSpaceID = space.id
                } label: {
                    Label("Mở phân vùng", systemImage: "safari")
                }

                Button {
                    _ = spaceStore.cloneSpace(space)
                } label: {
                    Label("Clone phân vùng mới", systemImage: "plus.square.on.square")
                }

                Button {
                    editingSpace = space
                } label: {
                    Label("Chỉnh sửa", systemImage: "pencil")
                }

                Button {
                    clearingSpace = space
                } label: {
                    Label("Xóa cookie / Đăng xuất", systemImage: "eraser")
                }

                Divider()

                Button(role: .destructive) {
                    deletingSpace = space
                } label: {
                    Label("Xóa phân vùng", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                _ = spaceStore.cloneSpace(space)
            } label: {
                Label("Clone", systemImage: "plus.square.on.square")
            }
            .tint(.indigo)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                deletingSpace = space
            } label: {
                Label("Xóa", systemImage: "trash")
            }

            Button {
                editingSpace = space
            } label: {
                Label("Sửa", systemImage: "pencil")
            }
            .tint(.orange)
        }
        .contextMenu {
            Button {
                activeSpaceID = space.id
            } label: {
                Label("Mở phân vùng", systemImage: "safari")
            }
            Button {
                _ = spaceStore.cloneSpace(space)
            } label: {
                Label("Clone phân vùng mới", systemImage: "plus.square.on.square")
            }
            Button {
                editingSpace = space
            } label: {
                Label("Chỉnh sửa", systemImage: "pencil")
            }
            Button {
                clearingSpace = space
            } label: {
                Label("Xóa cookie / Đăng xuất", systemImage: "eraser")
            }
            Divider()
            Button(role: .destructive) {
                deletingSpace = space
            } label: {
                Label("Xóa phân vùng", systemImage: "trash")
            }
        }
    }

    private var emptyStateView: some View {
        ContentUnavailableView {
            Label("Chưa có phân vùng nào", systemImage: "square.stack.3d.up")
        } description: {
            Text("Tạo nhiều phân vùng độc lập để đăng nhập nhiều tài khoản khác nhau trên cùng một trang web.")
        } actions: {
            Button {
                showBatchCreate = true
            } label: {
                Text("Tạo nhanh 5 phân vùng")
            }
            .buttonStyle(.borderedProminent)

            Button {
                showCreateSingle = true
            } label: {
                Text("Thêm 1 phân vùng")
            }
            .buttonStyle(.bordered)
        }
    }
}
