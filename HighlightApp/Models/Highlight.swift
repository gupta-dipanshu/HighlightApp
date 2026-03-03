import Foundation
import SwiftData

enum SourceType: String, Codable, CaseIterable {
    case kindle = "Kindle"
    case web = "Web"
    case manual = "Manual"
    case readwise = "Readwise"

    var icon: String {
        switch self {
        case .kindle: return "book.closed"
        case .web: return "globe"
        case .manual: return "square.and.pencil"
        case .readwise: return "highlighter"
        }
    }
}

@Model
final class Highlight {
    var id: UUID = UUID()
    var content: String = ""
    var title: String?
    var author: String?
    var sourceTypeRaw: String = "Manual"
    var sourceURL: String?
    var location: String?
    var note: String?
    var createdAt: Date = Date()
    var highlightedAt: Date?
    var lastReviewedAt: Date?
    var nextReviewAt: Date?
    var interval: Int = 0
    var reviewCount: Int = 0
    var tags: [String] = []

    // Review status flags - with defaults for migration
    var isFavorite: Bool = false
    var isMastered: Bool = false
    var isDiscarded: Bool = false

    // Legacy properties kept for backward compatibility (not used)
    var easeFactor: Double = 2.5
    var repetitions: Int = 0

    var sourceType: SourceType {
        get { SourceType(rawValue: sourceTypeRaw) ?? .manual }
        set { sourceTypeRaw = newValue.rawValue }
    }

    init(
        content: String,
        title: String? = nil,
        author: String? = nil,
        sourceType: SourceType = .manual,
        sourceURL: String? = nil,
        location: String? = nil,
        note: String? = nil,
        highlightedAt: Date? = nil,
        tags: [String] = []
    ) {
        self.id = UUID()
        self.content = content
        self.title = title
        self.author = author
        self.sourceTypeRaw = sourceType.rawValue
        self.sourceURL = sourceURL
        self.location = location
        self.note = note
        self.createdAt = Date()
        self.highlightedAt = highlightedAt
        self.lastReviewedAt = nil
        self.nextReviewAt = Date() // Available for review immediately
        self.interval = 0
        self.reviewCount = 0
        self.tags = tags
        self.isFavorite = false
        self.isMastered = false
        self.isDiscarded = false
    }

    /// Returns true if this highlight is due for review
    var isDueForReview: Bool {
        guard !isDiscarded else { return false }
        guard let nextReview = nextReviewAt else { return true }
        return nextReview <= Date()
    }

    /// Formatted source attribution
    var attribution: String {
        var parts: [String] = []
        if let author = author, !author.isEmpty {
            parts.append(author)
        }
        if let title = title, !title.isEmpty {
            parts.append(title)
        }
        if parts.isEmpty {
            return sourceType.rawValue
        }
        return parts.joined(separator: " · ")
    }

    /// Time since creation, formatted
    var timeAgo: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: createdAt, relativeTo: Date())
    }
}
