import Foundation
import os
import Supabase

/// Supabase client singleton
enum SupabaseServiceError: LocalizedError {
    case missingSupabaseHost
    case invalidSupabaseURL(String)
    case notConfigured
    case fetchLimitReached(maxPages: Int)

    var errorDescription: String? {
        switch self {
        case .missingSupabaseHost:
            return "Supabase host is missing. Configure `SUPABASE_URL` and ensure it includes `https://`."
        case .invalidSupabaseURL(let value):
            return "Invalid Supabase URL: \(value)"
        case .notConfigured:
            return "Supabase client is not configured. Check your project URL and anon key."
        case .fetchLimitReached(let maxPages):
            return "Supabase fetch stopped after \(maxPages) pages. Configure a larger page limit."
        }
    }
}

struct SupabaseFetchSummary: Sendable {
    var requestedPages: Int = 0
    var totalRows: Int = 0
    var reachedLimit: Bool = false
}

actor SupabaseService {
    static let shared = SupabaseService()

    private static let logger = Logger(subsystem: "com.highlights.app", category: "Supabase")
    private let fetchPageSize = 1000
    private let maxFetchPages = 20
    private var lastFetchSummary = SupabaseFetchSummary()

    static let configuredURLString: String = {
        Bundle.main.infoDictionary?["SUPABASE_URL"] as? String ?? ""
    }()

    static let configuredAnonKey: String = {
        Bundle.main.infoDictionary?["SUPABASE_ANON_KEY"] as? String ?? ""
    }()

    static var configuredHost: String {
        URL(string: configuredURLString)?.host ?? "unknown-host"
    }

    let client: SupabaseClient?
    let initError: SupabaseServiceError?

    private init() {
        if Self.configuredURLString.isEmpty || Self.configuredAnonKey.isEmpty {
            Self.logger.error("Supabase not configured. Copy Config.xcconfig.example → Config.xcconfig and fill in your credentials.")
            initError = .notConfigured
            client = nil
            return
        }

        guard let url = URL(string: Self.configuredURLString) else {
            initError = .invalidSupabaseURL(Self.configuredURLString)
            client = nil
            return
        }

        guard url.host != nil && !url.host!.isEmpty else {
            initError = .missingSupabaseHost
            client = nil
            return
        }

        client = SupabaseClient(
            supabaseURL: url,
            supabaseKey: Self.configuredAnonKey
        )
        initError = nil
    }

    private func ensureClient() throws -> SupabaseClient {
        if let initError {
            throw initError
        }

        guard let client = client else {
            throw SupabaseServiceError.notConfigured
        }
        return client
    }

    // MARK: - Highlight Sync

    /// Fetch all highlights from Supabase
    func fetchHighlights() async throws -> [SupabaseHighlight] {
        let (highlights, _) = try await fetchHighlightsInBatches(since: nil)
        return highlights
    }

    /// Fetch highlights updated after a given date
    func fetchHighlightsSince(_ date: Date) async throws -> [SupabaseHighlight] {
        let (highlights, _) = try await fetchHighlightsInBatches(since: date)
        return highlights
    }

    func fetchHighlightsInBatchesWithSummary(since date: Date?) async throws -> ([SupabaseHighlight], SupabaseFetchSummary) {
        try await fetchHighlightsInBatches(since: date)
    }

    private func fetchHighlightsInBatches(since date: Date?) async throws -> ([SupabaseHighlight], SupabaseFetchSummary) {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let db = try ensureClient()
        var highlights: [SupabaseHighlight] = []
        var offset = 0
        var summary = SupabaseFetchSummary()

        while true {
            let rangeStart = offset
            let rangeEnd = offset + fetchPageSize - 1
            var query = db
                .from("highlights")
                .select()
                .filter("deleted_at", operator: "is", value: "null")

            if let date = date {
                query = query.gt("updated_at", value: formatter.string(from: date))
            }

            Self.logger.info("Fetching highlights range \(rangeStart)-\(rangeEnd)")
            let page: [SupabaseHighlight] = try await query
                .order("updated_at", ascending: true)
                .range(from: rangeStart, to: rangeEnd)
                .execute()
                .value
            Self.logger.info("Supabase fetch returned \(page.count) rows")

            highlights.append(contentsOf: page)
            summary.requestedPages += 1
            summary.totalRows += page.count

            if page.count < fetchPageSize {
                lastFetchSummary = summary
                break
            }

            if summary.requestedPages >= maxFetchPages {
                summary.reachedLimit = true
                lastFetchSummary = summary
                Self.logger.warning("Supabase fetch reached max pages (\(self.maxFetchPages)); stopping pagination for stability.")
                break
            }

            offset += fetchPageSize
        }

        lastFetchSummary = summary
        return (highlights, summary)
    }

    func fetchSummary() -> SupabaseFetchSummary {
        lastFetchSummary
    }

    /// Upsert a highlight (insert or update)
    func upsertHighlight(_ highlight: SupabaseHighlight) async throws {
        let db = try ensureClient()
        try await db
            .from("highlights")
            .upsert(highlight, onConflict: "id")
            .execute()
    }

    /// Upsert multiple highlights
    func upsertHighlights(_ highlights: [SupabaseHighlight]) async throws {
        guard !highlights.isEmpty else { return }
        let db = try ensureClient()

        var offset = 0
        while offset < highlights.count {
            let page = Array(highlights[offset..<min(offset + fetchPageSize, highlights.count)])
            try await db
                .from("highlights")
                .upsert(page, onConflict: "id")
                .execute()
            offset += fetchPageSize
        }
    }

    /// Soft delete a highlight
    func deleteHighlight(id: UUID) async throws {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let db = try ensureClient()
        try await db
            .from("highlights")
            .update(["deleted_at": formatter.string(from: Date())])
            .eq("id", value: id.uuidString)
            .execute()
    }
}

// MARK: - Supabase Data Model

/// Codable struct matching the Supabase table schema
struct SupabaseHighlight: Codable, Sendable {
    let id: UUID
    let content: String
    let title: String?
    let author: String?
    let sourceType: String
    let sourceUrl: String?
    let location: String?
    let note: String?
    let tags: [String]
    let createdAt: Date
    let highlightedAt: Date?
    let lastReviewedAt: Date?
    let nextReviewAt: Date?
    let interval: Int
    let reviewCount: Int
    // These fields may not exist in older Supabase schemas - use defaults
    let isFavorite: Bool
    let isMastered: Bool
    let isDiscarded: Bool
    let updatedAt: Date
    let deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, content, title, author, location, note, tags, interval
        case sourceType = "source_type"
        case sourceUrl = "source_url"
        case createdAt = "created_at"
        case highlightedAt = "highlighted_at"
        case lastReviewedAt = "last_reviewed_at"
        case nextReviewAt = "next_review_at"
        case reviewCount = "review_count"
        case isFavorite = "is_favorite"
        case isMastered = "is_mastered"
        case isDiscarded = "is_discarded"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        content = try container.decode(String.self, forKey: .content)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        author = try container.decodeIfPresent(String.self, forKey: .author)
        sourceType = try container.decode(String.self, forKey: .sourceType)
        sourceUrl = try container.decodeIfPresent(String.self, forKey: .sourceUrl)
        location = try container.decodeIfPresent(String.self, forKey: .location)
        note = try container.decodeIfPresent(String.self, forKey: .note)
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        highlightedAt = try container.decodeIfPresent(Date.self, forKey: .highlightedAt)
        lastReviewedAt = try container.decodeIfPresent(Date.self, forKey: .lastReviewedAt)
        nextReviewAt = try container.decodeIfPresent(Date.self, forKey: .nextReviewAt)
        interval = try container.decodeIfPresent(Int.self, forKey: .interval) ?? 0
        reviewCount = try container.decodeIfPresent(Int.self, forKey: .reviewCount) ?? 0
        // New fields - default to false if column doesn't exist
        isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        isMastered = try container.decodeIfPresent(Bool.self, forKey: .isMastered) ?? false
        isDiscarded = try container.decodeIfPresent(Bool.self, forKey: .isDiscarded) ?? false
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        deletedAt = try container.decodeIfPresent(Date.self, forKey: .deletedAt)
    }

    /// Convert from local Highlight model
    init(from highlight: Highlight) {
        self.id = highlight.id
        self.content = highlight.content
        self.title = highlight.title
        self.author = highlight.author
        self.sourceType = highlight.sourceTypeRaw
        self.sourceUrl = highlight.sourceURL
        self.location = highlight.location
        self.note = highlight.note
        self.tags = highlight.tags
        self.createdAt = highlight.createdAt
        self.highlightedAt = highlight.highlightedAt
        self.lastReviewedAt = highlight.lastReviewedAt
        self.nextReviewAt = highlight.nextReviewAt
        self.interval = highlight.interval
        self.reviewCount = highlight.reviewCount
        self.isFavorite = highlight.isFavorite
        self.isMastered = highlight.isMastered
        self.isDiscarded = highlight.isDiscarded
        self.updatedAt = Date()
        self.deletedAt = nil
    }

    /// Apply this remote data to a local Highlight
    func applyTo(_ highlight: Highlight) {
        highlight.content = content
        highlight.title = title
        highlight.author = author
        highlight.sourceTypeRaw = sourceType
        highlight.sourceURL = sourceUrl
        highlight.location = location
        highlight.note = note
        highlight.tags = tags
        highlight.createdAt = createdAt
        highlight.highlightedAt = highlightedAt
        highlight.lastReviewedAt = lastReviewedAt
        highlight.nextReviewAt = nextReviewAt
        highlight.interval = interval
        highlight.reviewCount = reviewCount
        highlight.isFavorite = isFavorite
        highlight.isMastered = isMastered
        highlight.isDiscarded = isDiscarded
    }
}
