import SwiftUI

struct DownloadsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var downloadManager: DownloadManager

    @State private var sharePayload: ShareSheetPayload?
    @State private var showDeleteAllConfirm = false

    var body: some View {
        NavigationStack {
            Group {
                if downloadManager.items.isEmpty {
                    ContentUnavailableView {
                        Label("Chưa có tệp tải xuống", systemImage: "arrow.down.circle")
                    } description: {
                        Text("Các tệp bạn tải từ trang web sẽ được lưu tại đây và trong ứng dụng Tệp (Trên iPhone của tôi › MultiSpace › Downloads).")
                    }
                } else {
                    List {
                        if downloadManager.activeDownloadCount > 0 {
                            Section {
                                HStack(spacing: 10) {
                                    ProgressView()
                                    Text("Đang tải \(downloadManager.activeDownloadCount) tệp...")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }

                        Section {
                            ForEach(downloadManager.items) { item in
                                HStack(spacing: 12) {
                                    Image(systemName: iconName(for: item.filename))
                                        .font(.title3)
                                        .foregroundStyle(.tint)
                                        .frame(width: 28)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.filename)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(2)

                                        HStack(spacing: 6) {
                                            Text(item.formattedSize)
                                            Text("•")
                                            Text(item.createdAt, style: .relative)
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Button {
                                        sharePayload = ShareSheetPayload(items: [item.fileURL])
                                    } label: {
                                        Image(systemName: "square.and.arrow.up")
                                            .font(.body)
                                            .padding(6)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Chia sẻ hoặc lưu vào Tệp")
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        downloadManager.delete(item)
                                    } label: {
                                        Label("Xóa", systemImage: "trash")
                                    }
                                }
                            }
                        } header: {
                            Text("Đã tải (\(downloadManager.items.count))")
                        } footer: {
                            Text("Bấm nút chia sẻ ở mỗi tệp để mở hoặc lưu vào vị trí khác trong ứng dụng Tệp.")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Tệp đã tải xuống")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Đóng") { dismiss() }
                }

                if !downloadManager.items.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Xóa hết", role: .destructive) {
                            showDeleteAllConfirm = true
                        }
                    }
                }
            }
            .onAppear {
                downloadManager.refreshFiles()
            }
            .sheet(item: $sharePayload) { payload in
                ActivityView(activityItems: payload.items)
                    .presentationDetents([.medium, .large])
            }
            .alert("Xóa tất cả tệp đã tải?", isPresented: $showDeleteAllConfirm) {
                Button("Hủy", role: .cancel) {}
                Button("Xóa hết", role: .destructive) {
                    downloadManager.deleteAll()
                }
            } message: {
                Text("Thao tác này sẽ xóa toàn bộ \(downloadManager.items.count) tệp trong thư mục tải xuống của ứng dụng.")
            }
        }
    }

    private func iconName(for filename: String) -> String {
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf":
            return "doc.richtext"
        case "jpg", "jpeg", "png", "gif", "webp", "heic":
            return "photo"
        case "mp4", "mov", "mkv", "webm":
            return "film"
        case "mp3", "m4a", "wav":
            return "waveform"
        case "zip", "rar", "7z", "tar", "gz":
            return "doc.zipper"
        case "xls", "xlsx", "csv":
            return "tablecells"
        case "doc", "docx", "txt", "md":
            return "doc.text"
        default:
            return "doc"
        }
    }
}
