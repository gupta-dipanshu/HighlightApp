import Foundation
import SwiftData

/// Service to import highlights saved by the Share Extension
class ShareExtensionService {
    static let appGroupIdentifier = "group.com.dipanshugupta.highlights"

    /// Checks for pending highlights from the Share Extension and imports them
    /// - Parameter modelContext: The SwiftData model context to insert highlights into
    /// - Returns: Number of highlights imported
    @MainActor
    static func importPendingHighlights(modelContext: ModelContext) -> Int {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else {
            return 0
        }

        guard let pendingHighlights = userDefaults.array(forKey: "pendingHighlights") as? [[String: String]],
              !pendingHighlights.isEmpty else {
            return 0
        }

        var importedCount = 0

        for data in pendingHighlights {
            guard let content = data["content"], !content.isEmpty else { continue }

            let highlight = Highlight(
                content: content,
                title: data["title"]?.isEmpty == false ? data["title"] : nil,
                author: nil,
                sourceType: .web,
                sourceURL: data["url"]?.isEmpty == false ? data["url"] : nil
            )

            // Parse the saved date if available
            if let dateString = data["date"],
               let date = ISO8601DateFormatter().date(from: dateString) {
                highlight.createdAt = date
            }

            modelContext.insert(highlight)
            importedCount += 1
        }

        // Clear pending highlights after import
        userDefaults.removeObject(forKey: "pendingHighlights")

        return importedCount
    }

    /// Checks if there are pending highlights waiting to be imported
    static func hasPendingHighlights() -> Bool {
        guard let userDefaults = UserDefaults(suiteName: appGroupIdentifier) else {
            return false
        }

        guard let pendingHighlights = userDefaults.array(forKey: "pendingHighlights") as? [[String: String]] else {
            return false
        }

        return !pendingHighlights.isEmpty
    }
}
