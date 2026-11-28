import Foundation
import SwiftUI

struct WebSpace: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var name: String
    var homeURL: String
    var lastURL: String?
    var colorKey: String
    var iconName: String
    var useDesktopMode: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        homeURL: String = "https://www.google.com",
        lastURL: String? = nil,
        colorKey: String = "blue",
        iconName: String = "person.crop.circle.fill",
        useDesktopMode: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.homeURL = URLHelper.normalize(homeURL)
        self.lastURL = lastURL
        self.colorKey = colorKey
        self.iconName = iconName
        self.useDesktopMode = useDesktopMode
        self.createdAt = createdAt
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
