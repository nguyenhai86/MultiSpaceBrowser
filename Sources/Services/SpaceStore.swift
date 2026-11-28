import Foundation

@MainActor
final class SpaceStore: ObservableObject {
    @Published var spaces: [WebSpace] = []

    private let storageURL: URL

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
            return
        }

        // First launch: pre-create 5 isolated starter partitions.
        let starterColors = ["blue", "indigo", "purple", "teal", "orange"]
        self.spaces = (1...5).map { idx in
            WebSpace(
                name: "Tài khoản \(idx)",
                homeURL: "https://www.google.com",
                colorKey: starterColors[(idx - 1) % starterColors.count],
                iconName: "person.crop.circle.fill"
            )
        }
        save()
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
        iconName: String,
        useDesktopMode: Bool
    ) -> WebSpace {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let space = WebSpace(
            name: trimmedName.isEmpty ? "Phân vùng \(spaces.count + 1)" : trimmedName,
            homeURL: homeURL,
            colorKey: colorKey,
            iconName: iconName,
            useDesktopMode: useDesktopMode
        )
        spaces.append(space)
        save()
        return space
    }

    func batchAddSpaces(
        baseName: String,
        homeURL: String,
        count: Int,
        iconName: String,
        useDesktopMode: Bool
    ) {
        let trimmedBase = baseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = trimmedBase.isEmpty ? "Tài khoản" : trimmedBase
        let colors = WebSpace.availableColors.map(\.key)
        let existingCount = spaces.count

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
        }
        save()
    }

    @discardableResult
    func cloneSpace(_ source: WebSpace) -> WebSpace {
        let colors = WebSpace.availableColors.map(\.key)
        let nextColor = colors[spaces.count % colors.count]
        // Cloning intentionally creates a brand-new UUID so cookies/sessions are 100% isolated.
        let cloned = WebSpace(
            name: "\(source.name) (Bản sao)",
            homeURL: source.homeURL,
            lastURL: nil,
            colorKey: nextColor,
            iconName: source.iconName,
            useDesktopMode: source.useDesktopMode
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
}
