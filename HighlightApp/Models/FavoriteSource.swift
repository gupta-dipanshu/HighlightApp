import Foundation
import SwiftData

/// Tracks favorite books/articles (sources) at the title level
@Model
final class FavoriteSource {
    var id: UUID
    var title: String
    var author: String?
    var createdAt: Date

    init(title: String, author: String? = nil) {
        self.id = UUID()
        self.title = title
        self.author = author
        self.createdAt = Date()
    }
}
