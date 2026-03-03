import Foundation
import os
import SwiftData
import Combine

/// Manages bidirectional sync between local SwiftData and Supabase
private let logger = Logger(subsystem: "com.highlights.app", category: "Sync")

@MainActor
class SyncManager: ObservableObject {
    static let shared = SyncManager()

    @Published var isSyncing = false
    @Published var lastSyncDate: Date?
    @Published var syncError: String?
    @Published var lastSyncSummary: SyncSummary?

    private let lastSyncKey = "lastSyncDate"

    private init() {
        lastSyncDate = UserDefaults.standard.object(forKey: lastSyncKey) as? Date
    }

    /// Perform sync: push local changes, pull remote changes
    func sync(modelContext: ModelContext, forceFull: Bool = false) async {
        guard !isSyncing else { return }

        isSyncing = true
        syncError = nil
        lastSyncSummary = nil
        let start = Date()
        var pushed = 0
        var created = 0
        var updated = 0
        var deleted = 0
        var pagesFetched = 0
        var rowsFetched = 0

        let syncSince = forceFull ? nil : lastSyncDate

        do {
            // 1. Push local highlights to Supabase
            pushed = try await pushLocalChanges(modelContext: modelContext)

            // 2. Pull remote changes from Supabase
            let pullResult = try await pullRemoteChanges(modelContext: modelContext, since: syncSince)
            created = pullResult.created
            updated = pullResult.updated
            deleted = pullResult.deleted
            pagesFetched = pullResult.summary.requestedPages
            rowsFetched = pullResult.summary.totalRows

            // 3. Update last sync date
            lastSyncDate = Date()
            UserDefaults.standard.set(lastSyncDate, forKey: lastSyncKey)
            let elapsedMs = Int((Date().timeIntervalSince(start) * 1000).rounded())
            lastSyncSummary = SyncSummary(
                pushed: pushed,
                pulledCreated: created,
                pulledUpdated: updated,
                pulledDeleted: deleted,
                pagesFetched: pagesFetched,
                rowsFetched: rowsFetched,
                elapsedMs: elapsedMs,
                fetchLimitReached: pullResult.summary.reachedLimit
            )
            if pullResult.summary.reachedLimit {
                syncError = "Fetch limit reached after \(pullResult.summary.requestedPages) pages. Additional records may remain on the server."
            }

            logger.info("Sync completed successfully")
        } catch {
            syncError = mapSyncError(error)
            logger.error("Sync failed: \(error)")
        }

        isSyncing = false
    }

    func fullResync(modelContext: ModelContext) async {
        await sync(modelContext: modelContext, forceFull: true)
    }

    private func mapSyncError(_ error: Error) -> String {
        if let supabaseError = error as? SupabaseServiceError {
            if case .fetchLimitReached = supabaseError {
                return supabaseError.localizedDescription
            }
            return "\(supabaseError.localizedDescription)\nConfigure `SUPABASE_URL` and `SUPABASE_ANON_KEY` (currently: \(SupabaseService.configuredHost))."
        }

        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotFindHost:
                return "DNS failed for Supabase host '\(SupabaseService.configuredHost)'. This is usually a wrong project URL/hostname. Please verify your Supabase URL in `SUPABASE_URL`."
            case .notConnectedToInternet:
                return "No internet connection available. Check simulator network."
            case .networkConnectionLost:
                return "Network connection was lost during sync. Retry when connection is stable."
            case .timedOut:
                return "Sync timed out. Retry."
            case .badServerResponse:
                return "Bad server response from Supabase. Verify API URL/key and table permissions."
            default:
                return "Sync failed: \(urlError.localizedDescription)"
            }
        }

        return "Sync failed: \(error.localizedDescription)"
    }

    /// Push all local highlights to Supabase
    private func pushLocalChanges(modelContext: ModelContext) async throws -> Int {
        let descriptor = FetchDescriptor<Highlight>()
        let localHighlights = try modelContext.fetch(descriptor)

        guard !localHighlights.isEmpty else { return 0 }

        let supabaseHighlights = localHighlights.map { SupabaseHighlight(from: $0) }
        try await SupabaseService.shared.upsertHighlights(supabaseHighlights)

        logger.info("Pushed \(supabaseHighlights.count) highlights to Supabase")
        return supabaseHighlights.count
    }

    /// Pull remote changes and merge into local database
    private func pullRemoteChanges(modelContext: ModelContext, since lastSync: Date?) async throws -> (created: Int, updated: Int, deleted: Int, summary: SupabaseFetchSummary) {
        // Fetch all remote highlights (or since last sync for incremental)
        let remoteHighlights: [SupabaseHighlight]
        let fetchSummary: SupabaseFetchSummary
        (remoteHighlights, fetchSummary) = try await SupabaseService.shared.fetchHighlightsInBatchesWithSummary(since: lastSync)

        guard !remoteHighlights.isEmpty else {
            logger.info("No new remote highlights")
            return (0, 0, 0, fetchSummary)
        }

        // Get all local highlights for merging
        let descriptor = FetchDescriptor<Highlight>()
        let localHighlights = try modelContext.fetch(descriptor)
        let localById = Dictionary(uniqueKeysWithValues: localHighlights.map { ($0.id, $0) })

        var created = 0
        var updated = 0
        var deleted = 0

        for remote in remoteHighlights {
            if let local = localById[remote.id] {
                // Existing highlight - check if deleted or update
                if remote.deletedAt != nil {
                    modelContext.delete(local)
                    deleted += 1
                } else {
                    remote.applyTo(local)
                    updated += 1
                }
            } else if remote.deletedAt == nil {
                // New highlight from remote
                let newHighlight = Highlight(
                    content: remote.content,
                    title: remote.title,
                    author: remote.author,
                    sourceType: SourceType(rawValue: remote.sourceType) ?? .manual,
                    sourceURL: remote.sourceUrl,
                    location: remote.location,
                    note: remote.note,
                    highlightedAt: remote.highlightedAt,
                    tags: remote.tags
                )
                // Override auto-generated values with remote values
                newHighlight.id = remote.id
                newHighlight.createdAt = remote.createdAt
                newHighlight.lastReviewedAt = remote.lastReviewedAt
                newHighlight.nextReviewAt = remote.nextReviewAt
                newHighlight.interval = remote.interval
                newHighlight.reviewCount = remote.reviewCount
                newHighlight.isFavorite = remote.isFavorite
                newHighlight.isMastered = remote.isMastered
                newHighlight.isDiscarded = remote.isDiscarded

                modelContext.insert(newHighlight)
                created += 1
            }
        }

        logger.info("Pulled from Supabase: \(created) created, \(updated) updated, \(deleted) deleted")
        return (created, updated, deleted, fetchSummary)
    }

    /// Delete a highlight both locally and remotely
    func deleteHighlight(_ highlight: Highlight, modelContext: ModelContext) async {
        let highlightId = highlight.id

        // Delete locally
        modelContext.delete(highlight)

        // Delete remotely (soft delete)
        do {
            try await SupabaseService.shared.deleteHighlight(id: highlightId)
            logger.info("Deleted highlight \(highlightId) from Supabase")
        } catch {
            logger.error("Failed to delete from Supabase: \(error)")
        }
    }

    /// Save a single highlight to Supabase
    func saveHighlight(_ highlight: Highlight) async {
        do {
            let supabaseHighlight = SupabaseHighlight(from: highlight)
            try await SupabaseService.shared.upsertHighlight(supabaseHighlight)
            logger.info("Saved highlight to Supabase")
        } catch {
            logger.error("Failed to save to Supabase: \(error)")
        }
    }
}

struct SyncSummary: Sendable {
    let pushed: Int
    let pulledCreated: Int
    let pulledUpdated: Int
    let pulledDeleted: Int
    let pagesFetched: Int
    let rowsFetched: Int
    let elapsedMs: Int
    let fetchLimitReached: Bool
}
