import Foundation
import SwiftData

@Model
final class ReviewStats {
    var id: UUID
    var date: Date  // Normalized to start of day
    var reviewCount: Int

    init(date: Date = Date()) {
        self.id = UUID()
        self.date = Calendar.current.startOfDay(for: date)
        self.reviewCount = 0
    }

    /// Increment the review count for this day
    func incrementReviewCount() {
        reviewCount += 1
    }
}

// MARK: - Streak Calculator

struct StreakCalculator {

    /// Calculate current streak from review stats
    /// A streak is consecutive days with at least 1 review, ending today or yesterday
    static func currentStreak(from stats: [ReviewStats]) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        // Sort by date descending
        let sortedStats = stats
            .filter { $0.reviewCount > 0 }
            .sorted { $0.date > $1.date }

        guard !sortedStats.isEmpty else { return 0 }

        // Check if most recent review was today or yesterday
        let mostRecent = sortedStats[0].date
        let daysDiff = calendar.dateComponents([.day], from: mostRecent, to: today).day ?? 0

        // If last review was more than 1 day ago, streak is broken
        if daysDiff > 1 {
            return 0
        }

        var streak = 0
        var expectedDate = daysDiff == 0 ? today : calendar.date(byAdding: .day, value: -1, to: today)!

        for stat in sortedStats {
            let statDate = calendar.startOfDay(for: stat.date)

            if statDate == expectedDate {
                streak += 1
                expectedDate = calendar.date(byAdding: .day, value: -1, to: expectedDate)!
            } else if statDate < expectedDate {
                // Gap in dates, streak ends
                break
            }
        }

        return streak
    }

    /// Calculate longest streak ever
    static func longestStreak(from stats: [ReviewStats]) -> Int {
        let calendar = Calendar.current

        // Sort by date ascending
        let sortedStats = stats
            .filter { $0.reviewCount > 0 }
            .sorted { $0.date < $1.date }

        guard !sortedStats.isEmpty else { return 0 }

        var longestStreak = 1
        var currentStreak = 1
        var previousDate = sortedStats[0].date

        for stat in sortedStats.dropFirst() {
            let daysDiff = calendar.dateComponents([.day], from: previousDate, to: stat.date).day ?? 0

            if daysDiff == 1 {
                currentStreak += 1
                longestStreak = max(longestStreak, currentStreak)
            } else if daysDiff > 1 {
                currentStreak = 1
            }
            // daysDiff == 0 means same day, skip

            previousDate = stat.date
        }

        return longestStreak
    }

    /// Get reviews done today
    static func reviewsToday(from stats: [ReviewStats]) -> Int {
        let today = Calendar.current.startOfDay(for: Date())
        return stats.first { Calendar.current.isDate($0.date, inSameDayAs: today) }?.reviewCount ?? 0
    }

    /// Get total reviews all time
    static func totalReviews(from stats: [ReviewStats]) -> Int {
        stats.reduce(0) { $0 + $1.reviewCount }
    }

    /// Get average reviews per day (only counting days with reviews)
    static func averageReviewsPerDay(from stats: [ReviewStats]) -> Double {
        let activeDays = stats.filter { $0.reviewCount > 0 }
        guard !activeDays.isEmpty else { return 0 }
        let total = activeDays.reduce(0) { $0 + $1.reviewCount }
        return Double(total) / Double(activeDays.count)
    }

    /// Get dates with reviews in the last N days
    static func reviewDates(from stats: [ReviewStats], lastDays: Int = 30) -> Set<Date> {
        let calendar = Calendar.current
        let cutoff = calendar.date(byAdding: .day, value: -lastDays, to: Date())!

        return Set(stats
            .filter { $0.reviewCount > 0 && $0.date >= cutoff }
            .map { calendar.startOfDay(for: $0.date) })
    }
}
