import Foundation

enum SpaceBackupError: LocalizedError {
    case invalidFormat
    case emptyBackup

    var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "Tệp sao lưu không đúng định dạng JSON của MultiSpace."
        case .emptyBackup:
            return "Tệp sao lưu không chứa phân vùng nào."
        }
    }
}

@MainActor
final class SpaceStore: ObservableObject {
    @Published var spaces: [WebSpace] = []

    private let storageURL: URL
    private let lastActiveKey = "MultiSpaceBrowser.lastActiveSpaceID"

    var lastActiveSpaceID: UUID? {
        get {
            guard let raw = UserDefaults.standard.string(forKey: lastActiveKey) else { return nil }
            return UUID(uuidString: raw)
        }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue.uuidString, forKey: lastActiveKey)
            } else {
                UserDefaults.standard.removeObject(forKey: lastActiveKey)
            }
        }
    }

    init() {
        let baseDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let appDir = baseDir.appendingPathComponent("MultiSpaceBrowser", isDirectory: true)
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        self.storageURL = appDir.appendingPathComponent("spaces.json")

        load()
    }

    private func load() {
        if let data = try? Data(contentsOf: storageURL),
           let decoded = try? JSONDecoder().decode([WebSpace].self, from: data) {
            self.spaces = decoded
        } else {
            self.spaces = []
        }
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(spaces) {
            try? data.write(to: storageURL, options: [.atomic])
        }
    }

    @discardableResult
    func addSpace(
        name: String,
        homeURL: String,
        colorKey: String,
        iconName: String = "person.crop.circle.fill",
        useDesktopMode: Bool,
        note: String = "",
        pageZoom: Double = 1.0,
        autoRefreshInterval: Int = 0,
        proxy: SpaceProxyConfig = SpaceProxyConfig()
    ) -> WebSpace {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let space = WebSpace(
            name: trimmedName.isEmpty ? "TK \(spaces.count + 1)" : trimmedName,
            homeURL: homeURL,
            colorKey: colorKey,
            iconName: iconName,
            useDesktopMode: useDesktopMode,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            pageZoom: pageZoom,
            autoRefreshInterval: autoRefreshInterval,
            proxy: proxy
        )
        spaces.append(space)
        save()
        return space
    }

    @discardableResult
    func batchAddSpaces(
        baseName: String,
        homeURL: String,
        count: Int,
        iconName: String = "person.crop.circle.fill",
        useDesktopMode: Bool
    ) -> [WebSpace] {
        let trimmedBase = baseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = trimmedBase.isEmpty ? "TK" : trimmedBase
        let colors = WebSpace.availableColors.map(\.key)
        let existingCount = spaces.count
        var created: [WebSpace] = []

        for index in 1...max(1, count) {
            let colorKey = colors[(existingCount + index - 1) % colors.count]
            let space = WebSpace(
                name: "\(prefix) \(index)",
                homeURL: homeURL,
                colorKey: colorKey,
                iconName: iconName,
                useDesktopMode: useDesktopMode
            )
            spaces.append(space)
            created.append(space)
        }
        save()
        return created
    }

    @discardableResult
    func cloneSpace(_ source: WebSpace) -> WebSpace {
        let colors = WebSpace.availableColors.map(\.key)
        let nextColor = colors[spaces.count % colors.count]
        let cloned = WebSpace(
            name: "\(source.name) (Clone)",
            homeURL: source.homeURL,
            lastURL: nil,
            colorKey: nextColor,
            iconName: source.iconName,
            useDesktopMode: source.useDesktopMode,
            note: source.note,
            pageZoom: source.pageZoom,
            autoRefreshInterval: source.autoRefreshInterval,
            proxy: source.proxy
        )
        if let idx = spaces.firstIndex(where: { $0.id == source.id }) {
            spaces.insert(cloned, at: idx + 1)
        } else {
            spaces.append(cloned)
        }
        save()
        return cloned
    }

    func updateSpace(_ updated: WebSpace) {
        guard let idx = spaces.firstIndex(where: { $0.id == updated.id }) else { return }
        spaces[idx] = updated
        save()
    }

    func updateLastURL(for id: UUID, url: String) {
        guard let idx = spaces.firstIndex(where: { $0.id == id }) else { return }
        if spaces[idx].lastURL != url {
            spaces[idx].lastURL = url
            save()
        }
    }

    func resetLastURL(for id: UUID) {
        guard let idx = spaces.firstIndex(where: { $0.id == id }) else { return }
        spaces[idx].lastURL = nil
        save()
    }

    func deleteSpace(id: UUID, sessionManager: WebSessionManager) {
        spaces.removeAll { $0.id == id }
        if lastActiveSpaceID == id {
            lastActiveSpaceID = spaces.first?.id
        }
        save()
        sessionManager.destroyAndRemoveDataStore(for: id)
    }

    func moveSpaces(from source: IndexSet, to destination: Int) {
        spaces.move(fromOffsets: source, toOffset: destination)
        save()
    }

    func space(with id: UUID) -> WebSpace? {
        spaces.first { $0.id == id }
    }

    // MARK: - Backup & Restore

    func exportBackupData() throws -> Data {
        let payload = SpaceBackupPayload(spaces: spaces)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    @discardableResult
    func importBackupData(
        _ data: Data,
        replaceExisting: Bool,
        sessionManager: WebSessionManager
    ) throws -> Int {
        let importedSpaces: [WebSpace]
        let isoDecoder = JSONDecoder()
        isoDecoder.dateDecodingStrategy = .iso8601

        if let payload = try? isoDecoder.decode(SpaceBackupPayload.self, from: data) {
            importedSpaces = payload.spaces
        } else if let direct = try? isoDecoder.decode([WebSpace].self, from: data) {
            importedSpaces = direct
        } else if let fallback = try? JSONDecoder().decode([WebSpace].self, from: data) {
            importedSpaces = fallback
        } else {
            throw SpaceBackupError.invalidFormat
        }

        guard !importedSpaces.isEmpty else {
            throw SpaceBackupError.emptyBackup
        }

        if replaceExisting {
            let oldIDs = spaces.map(\.id)
            for id in oldIDs {
                sessionManager.destroyAndRemoveDataStore(for: id)
            }
            spaces = importedSpaces.map { item in
                WebSpace(
                    id: UUID(),
                    name: item.name,
                    homeURL: item.homeURL,
                    lastURL: nil,
                    colorKey: item.colorKey,
                    iconName: item.iconName,
                    useDesktopMode: item.useDesktopMode,
                    note: item.note,
                    pageZoom: item.pageZoom,
                    autoRefreshInterval: item.autoRefreshInterval,
                    proxy: item.proxy,
                    createdAt: item.createdAt
                )
            }
            lastActiveSpaceID = spaces.first?.id
        } else {
            let existingIDs = Set(spaces.map(\.id))
            let prepared = importedSpaces.map { item -> WebSpace in
                let freshID = existingIDs.contains(item.id) ? UUID() : item.id
                return WebSpace(
                    id: freshID,
                    name: item.name,
                    homeURL: item.homeURL,
                    lastURL: nil,
                    colorKey: item.colorKey,
                    iconName: item.iconName,
                    useDesktopMode: item.useDesktopMode,
                    note: item.note,
                    pageZoom: item.pageZoom,
                    autoRefreshInterval: item.autoRefreshInterval,
                    proxy: item.proxy,
                    createdAt: item.createdAt
                )
            }
            spaces.append(contentsOf: prepared)
            if lastActiveSpaceID == nil {
                lastActiveSpaceID = spaces.first?.id
            }
        }

        save()
        return importedSpaces.count
    }
}
