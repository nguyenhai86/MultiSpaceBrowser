import Foundation
import WebKit

struct DownloadedItem: Identifiable, Equatable {
    let id: URL
    let filename: String
    let fileURL: URL
    let createdAt: Date
    let fileSize: Int64

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
}

struct DownloadBannerEvent: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let fileURL: URL?
    let isError: Bool
}

@MainActor
final class DownloadManager: NSObject, ObservableObject {
    @Published private(set) var items: [DownloadedItem] = []
    @Published private(set) var activeDownloadCount: Int = 0
    @Published var latestEvent: DownloadBannerEvent?

    private struct ActiveTransfer {
        let download: WKDownload
        let destinationURL: URL?
        let filename: String
    }

    private var activeTransfers: [ObjectIdentifier: ActiveTransfer] = [:]
    private let downloadsDirectory: URL

    override init() {
        let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.downloadsDirectory = docsDir.appendingPathComponent("Downloads", isDirectory: true)
        super.init()
        try? FileManager.default.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)
        refreshFiles()
    }

    func attach(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        activeTransfers[key] = ActiveTransfer(download: download, destinationURL: nil, filename: "tệp")
        activeDownloadCount = activeTransfers.count
        download.delegate = self
    }

    func refreshFiles() {
        try? FileManager.default.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)
        let keys: [URLResourceKey] = [.creationDateKey, .contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: downloadsDirectory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            items = []
            return
        }

        let loaded: [DownloadedItem] = urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else {
                return nil
            }
            let date = values.contentModificationDate ?? values.creationDate ?? Date()
            let size = Int64(values.fileSize ?? 0)
            return DownloadedItem(
                id: url,
                filename: url.lastPathComponent,
                fileURL: url,
                createdAt: date,
                fileSize: size
            )
        }

        items = loaded.sorted { $0.createdAt > $1.createdAt }
    }

    func delete(_ item: DownloadedItem) {
        try? FileManager.default.removeItem(at: item.fileURL)
        refreshFiles()
    }

    func deleteAll() {
        for item in items {
            try? FileManager.default.removeItem(at: item.fileURL)
        }
        refreshFiles()
    }

    private func uniqueDestinationURL(for suggestedFilename: String) -> URL {
        try? FileManager.default.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)
        let sanitized = suggestedFilename
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = sanitized.isEmpty ? "download-\(Int(Date().timeIntervalSince1970))" : sanitized

        var candidate = downloadsDirectory.appendingPathComponent(finalName)
        let fm = FileManager.default
        if !fm.fileExists(atPath: candidate.path) {
            return candidate
        }

        let ext = candidate.pathExtension
        let base = candidate.deletingPathExtension().lastPathComponent
        var counter = 1
        while fm.fileExists(atPath: candidate.path) {
            let nextName = ext.isEmpty ? "\(base) (\(counter))" : "\(base) (\(counter)).\(ext)"
            candidate = downloadsDirectory.appendingPathComponent(nextName)
            counter += 1
        }
        return candidate
    }
}

extension DownloadManager: WKDownloadDelegate {
    func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        let dest = uniqueDestinationURL(for: suggestedFilename)
        let key = ObjectIdentifier(download)
        activeTransfers[key] = ActiveTransfer(
            download: download,
            destinationURL: dest,
            filename: dest.lastPathComponent
        )
        activeDownloadCount = activeTransfers.count
        latestEvent = DownloadBannerEvent(
            message: "Đang tải \(dest.lastPathComponent)...",
            fileURL: nil,
            isError: false
        )
        completionHandler(dest)
    }

    func downloadDidFinish(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        let transfer = activeTransfers.removeValue(forKey: key)
        activeDownloadCount = activeTransfers.count
        refreshFiles()
        if let transfer {
            latestEvent = DownloadBannerEvent(
                message: "Đã tải xong: \(transfer.filename)",
                fileURL: transfer.destinationURL,
                isError: false
            )
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let key = ObjectIdentifier(download)
        let transfer = activeTransfers.removeValue(forKey: key)
        activeDownloadCount = activeTransfers.count
        if let url = transfer?.destinationURL {
            try? FileManager.default.removeItem(at: url)
        }
        refreshFiles()
        latestEvent = DownloadBannerEvent(
            message: "Tải xuống thất bại: \(error.localizedDescription)",
            fileURL: nil,
            isError: true
        )
    }
}
