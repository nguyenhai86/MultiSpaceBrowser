import Foundation
import Network
import SwiftUI
import UniformTypeIdentifiers

enum ProxyScheme: String, Codable, CaseIterable, Hashable {
    case none
    case http
    case socks5

    var displayName: String {
        switch self {
        case .none: return "Không dùng"
        case .http: return "HTTP"
        case .socks5: return "SOCKS5"
        }
    }
}

struct SpaceProxyConfig: Codable, Equatable, Hashable {
    var scheme: ProxyScheme = .none
    var host: String = ""
    var port: Int = 8080
    var username: String = ""
    var password: String = ""

    var trimmedHost: String {
        host.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isEnabled: Bool {
        scheme != .none && !trimmedHost.isEmpty && (1...65535).contains(port)
    }

    var displaySummary: String? {
        guard isEnabled else { return nil }
        return "\(scheme.displayName) \(trimmedHost):\(port)"
    }

    func makeNetworkProxyConfiguration() -> ProxyConfiguration? {
        guard isEnabled, let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            return nil
        }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(trimmedHost), port: nwPort)
        var config: ProxyConfiguration
        switch scheme {
        case .none:
            return nil
        case .http:
            config = ProxyConfiguration(httpCONNECTProxy: endpoint)
        case .socks5:
            config = ProxyConfiguration(socksv5Proxy: endpoint)
        }
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedUser.isEmpty {
            config.applyCredential(username: trimmedUser, password: password)
        }
        return config
    }

    /// Parses common proxy string formats:
    /// - `host:port`
    /// - `host:port:user:pass`
    /// - `http://user:pass@host:port`
    /// - `socks5://user:pass@host:port`
    static func parseQuickString(_ raw: String, defaultScheme: ProxyScheme = .http) -> SpaceProxyConfig? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.contains("://"), let url = URL(string: trimmed), let host = url.host, let port = url.port {
            let schemeLower = (url.scheme ?? "").lowercased()
            let parsedScheme: ProxyScheme
            if schemeLower.hasPrefix("socks") {
                parsedScheme = .socks5
            } else {
                parsedScheme = .http
            }
            return SpaceProxyConfig(
                scheme: parsedScheme,
                host: host,
                port: port,
                username: url.user ?? "",
                password: url.password ?? ""
            )
        }

        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2, let port = Int(parts[1]), (1...65535).contains(port) else {
            return nil
        }
        let parsedHost = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !parsedHost.isEmpty else { return nil }
        let user = parts.count >= 3 ? parts[2] : ""
        let pass = parts.count >= 4 ? parts[3...].joined(separator: ":") : ""
        let chosenScheme = defaultScheme == .none ? .http : defaultScheme
        return SpaceProxyConfig(
            scheme: chosenScheme,
            host: parsedHost,
            port: port,
            username: user,
            password: pass
        )
    }
}

struct WebSpace: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var name: String
    var homeURL: String
    var lastURL: String?
    var colorKey: String
    var iconName: String
    var useDesktopMode: Bool
    var note: String
    var pageZoom: Double
    var autoRefreshInterval: Int
    var proxy: SpaceProxyConfig
    var createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, name, homeURL, lastURL, colorKey, iconName, useDesktopMode
        case note, pageZoom, autoRefreshInterval, proxy, createdAt
    }

    init(
        id: UUID = UUID(),
        name: String,
        homeURL: String = "https://www.google.com",
        lastURL: String? = nil,
        colorKey: String = "blue",
        iconName: String = "person.crop.circle.fill",
        useDesktopMode: Bool = false,
        note: String = "",
        pageZoom: Double = 1.0,
        autoRefreshInterval: Int = 0,
        proxy: SpaceProxyConfig = SpaceProxyConfig(),
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.homeURL = URLHelper.normalize(homeURL)
        self.lastURL = lastURL
        self.colorKey = colorKey
        self.iconName = iconName
        self.useDesktopMode = useDesktopMode
        self.note = note
        self.pageZoom = Self.clampedZoom(pageZoom)
        self.autoRefreshInterval = max(0, autoRefreshInterval)
        self.proxy = proxy
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        homeURL = try container.decode(String.self, forKey: .homeURL)
        lastURL = try container.decodeIfPresent(String.self, forKey: .lastURL)
        colorKey = try container.decodeIfPresent(String.self, forKey: .colorKey) ?? "blue"
        iconName = try container.decodeIfPresent(String.self, forKey: .iconName) ?? "person.crop.circle.fill"
        useDesktopMode = try container.decodeIfPresent(Bool.self, forKey: .useDesktopMode) ?? false
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        pageZoom = Self.clampedZoom(try container.decodeIfPresent(Double.self, forKey: .pageZoom) ?? 1.0)
        autoRefreshInterval = max(0, try container.decodeIfPresent(Int.self, forKey: .autoRefreshInterval) ?? 0)
        proxy = try container.decodeIfPresent(SpaceProxyConfig.self, forKey: .proxy) ?? SpaceProxyConfig()
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    static func clampedZoom(_ value: Double) -> Double {
        min(2.0, max(0.5, value))
    }

    var effectiveURLString: String {
        if let lastURL, !lastURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return lastURL
        }
        return homeURL
    }

    var displayHost: String {
        let candidate = effectiveURLString
        if let url = URL(string: candidate), let host = url.host, !host.isEmpty {
            return host.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
        }
        return candidate
    }

    var accentColor: Color {
        Self.color(for: colorKey)
    }

    var zoomPercentageText: String {
        "\(Int((pageZoom * 100).rounded()))%"
    }

    var autoRefreshLabel: String {
        Self.autoRefreshLabel(for: autoRefreshInterval)
    }

    static let zoomOptions: [Double] = [0.75, 0.85, 1.0, 1.15, 1.25, 1.5]

    static let autoRefreshOptions: [(seconds: Int, label: String)] = [
        (0, "Tắt"),
        (15, "15 giây"),
        (30, "30 giây"),
        (60, "1 phút"),
        (180, "3 phút"),
        (300, "5 phút")
    ]

    static func autoRefreshLabel(for seconds: Int) -> String {
        if let match = autoRefreshOptions.first(where: { $0.seconds == seconds }) {
            return match.label
        }
        return seconds > 0 ? "\(seconds) giây" : "Tắt"
    }

    static let availableColors: [(key: String, label: String, color: Color)] = [
        ("blue", "Xanh dương", .blue),
        ("indigo", "Chàm", .indigo),
        ("purple", "Tím", .purple),
        ("pink", "Hồng", .pink),
        ("red", "Đỏ", .red),
        ("orange", "Cam", .orange),
        ("teal", "Xanh ngọc", .teal),
        ("green", "Xanh lá", .green)
    ]

    static let availableIcons: [String] = [
        "person.crop.circle.fill",
        "person.2.fill",
        "briefcase.fill",
        "cart.fill",
        "globe",
        "star.fill",
        "flame.fill",
        "bolt.fill",
        "bubble.left.and.bubble.right.fill",
        "envelope.fill",
        "gamecontroller.fill",
        "tray.full.fill"
    ]

    static func color(for key: String) -> Color {
        availableColors.first(where: { $0.key == key })?.color ?? .blue
    }
}

struct SpaceBackupPayload: Codable {
    var version: Int = 2
    var exportedAt: Date = Date()
    var spaces: [WebSpace]
}

struct SpaceBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum URLHelper {
    static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "https://www.google.com"
        }

        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return trimmed
        }

        if !trimmed.contains(" ") && trimmed.contains(".") {
            return "https://\(trimmed)"
        }

        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
        return "https://www.google.com/search?q=\(encoded)"
    }
}
