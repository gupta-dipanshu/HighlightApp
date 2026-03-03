import Foundation

/// Review actions for highlight-based spaced repetition
/// Unlike memorization apps, this focuses on rediscovery and curation
enum ReviewAction: CaseIterable {
    case done       // Reviewed, schedule at normal interval
    case favorite   // Love this, see more often
    case master     // Learned enough, see less often
    case discard    // Not valuable, remove from reviews

    var label: String {
        switch self {
        case .done: return "Done"
        case .favorite: return "Favorite"
        case .master: return "Master"
        case .discard: return "Discard"
        }
    }

    var icon: String {
        switch self {
        case .done: return "checkmark"
        case .favorite: return "heart.fill"
        case .master: return "sparkles"
        case .discard: return "xmark"
        }
    }
}

struct SpacedRepetition {

    // MARK: - Interval Constants

    /// Normal progression intervals (in days)
    private static let normalIntervals = [1, 3, 7, 14, 30, 60]

    /// Favorite highlights appear more frequently
    private static let favoriteInterval = 5

    /// Mastered highlights appear rarely
    private static let masteredInterval = 90

    // MARK: - Review Processing

    /// Process a review action for a highlight
    static func processReview(_ highlight: Highlight, action: ReviewAction) {
        highlight.lastReviewedAt = Date()
        highlight.reviewCount += 1

        switch action {
        case .done:
            processDone(highlight)

        case .favorite:
            highlight.isFavorite = true
            highlight.isMastered = false
            highlight.nextReviewAt = nextDate(days: favoriteInterval)

        case .master:
            highlight.isMastered = true
            highlight.nextReviewAt = nextDate(days: masteredInterval)

        case .discard:
            highlight.isDiscarded = true
            highlight.nextReviewAt = nil
        }
    }

    /// Normal "Done" action - progress through intervals
    private static func processDone(_ highlight: Highlight) {
        // If favorited, use favorite interval
        if highlight.isFavorite {
            highlight.nextReviewAt = nextDate(days: favoriteInterval)
            return
        }

        // If mastered, use mastered interval
        if highlight.isMastered {
            highlight.nextReviewAt = nextDate(days: masteredInterval)
            return
        }

        // Progress through normal intervals based on review count
        let intervalIndex = min(highlight.reviewCount - 1, normalIntervals.count - 1)
        let days = normalIntervals[max(0, intervalIndex)]
        highlight.interval = days
        highlight.nextReviewAt = nextDate(days: days)
    }

    /// Toggle favorite status (can be used from card actions)
    static func toggleFavorite(_ highlight: Highlight) {
        highlight.isFavorite.toggle()

        // If becoming favorite and currently mastered, unmask
        if highlight.isFavorite && highlight.isMastered {
            highlight.isMastered = false
        }
    }

    /// Restore a discarded highlight
    static func restore(_ highlight: Highlight) {
        highlight.isDiscarded = false
        highlight.nextReviewAt = Date() // Available immediately
    }

    // MARK: - Helpers

    private static func nextDate(days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
    }

    /// Returns a human-readable string for when the next review is due
    static func nextReviewDescription(for highlight: Highlight) -> String {
        if highlight.isDiscarded {
            return "Discarded"
        }

        guard let nextReview = highlight.nextReviewAt else {
            return "Ready for review"
        }

        let calendar = Calendar.current
        let now = Date()

        if nextReview <= now {
            return "Due now"
        }

        let components = calendar.dateComponents([.day, .hour], from: now, to: nextReview)

        if let days = components.day, days > 0 {
            return days == 1 ? "Tomorrow" : "In \(days) days"
        } else if let hours = components.hour, hours > 0 {
            return hours == 1 ? "In 1 hour" : "In \(hours) hours"
        }

        return "Soon"
    }
}
