import Foundation

/// Parser for Kindle's "My Clippings.txt" format
struct KindleParser {

    struct ParsedHighlight {
        let content: String
        let title: String?
        let author: String?
        let location: String?
        let addedDate: Date?
    }

    struct ParseResult {
        let highlights: [ParsedHighlight]
        let errors: [String]
        let duplicatesSkipped: Int
    }

    /// Parses the My Clippings.txt file content
    /// - Parameter content: The raw text content of the file
    /// - Returns: Array of parsed highlights
    static func parse(_ content: String) -> ParseResult {
        var highlights: [ParsedHighlight] = []
        var errors: [String] = []
        var seenContent: Set<String> = []
        var duplicatesSkipped = 0

        // Split by the separator
        let separator = "=========="
        let entries = content.components(separatedBy: separator)

        for entry in entries {
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if let highlight = parseEntry(trimmed) {
                // Check for duplicates based on content
                let normalizedContent = highlight.content.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                if seenContent.contains(normalizedContent) {
                    duplicatesSkipped += 1
                    continue
                }
                seenContent.insert(normalizedContent)
                highlights.append(highlight)
            } else {
                // Only log error if entry seems substantive
                if trimmed.count > 20 {
                    errors.append("Failed to parse entry: \(String(trimmed.prefix(50)))...")
                }
            }
        }

        return ParseResult(
            highlights: highlights,
            errors: errors,
            duplicatesSkipped: duplicatesSkipped
        )
    }

    /// Parses a single clipping entry
    private static func parseEntry(_ entry: String) -> ParsedHighlight? {
        let lines = entry.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        guard lines.count >= 2 else { return nil }

        // First line: Title (Author) or just Title
        let (title, author) = parseTitleAuthor(lines[0])

        // Second line: Location and date info
        // Format: "- Your Highlight on Location 123-125 | Added on Monday, January 1, 2024 12:00:00 AM"
        // Or: "- Your Highlight on page 42 | Added on ..."
        let (location, addedDate) = parseMetadata(lines[1])

        // Skip bookmarks and notes (we only want highlights)
        if lines[1].contains("Your Bookmark") || lines[1].contains("Your Note") {
            return nil
        }

        // Remaining lines are the highlight content
        let contentLines = Array(lines.dropFirst(2))
        let content = contentLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)

        // Skip empty highlights
        guard !content.isEmpty else { return nil }

        return ParsedHighlight(
            content: content,
            title: title,
            author: author,
            location: location,
            addedDate: addedDate
        )
    }

    /// Parses "Title (Author)" format
    private static func parseTitleAuthor(_ line: String) -> (title: String?, author: String?) {
        // Pattern: "Book Title (Author Name)"
        // Handle nested parentheses by finding the last opening paren that has a matching close at end
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)

        guard trimmed.hasSuffix(")") else {
            return (trimmed.isEmpty ? nil : trimmed, nil)
        }

        // Find the matching opening parenthesis for the closing one at the end
        var depth = 0
        var authorStartIndex: String.Index? = nil

        for i in trimmed.indices.reversed() {
            let char = trimmed[i]
            if char == ")" {
                depth += 1
            } else if char == "(" {
                depth -= 1
                if depth == 0 {
                    authorStartIndex = i
                    break
                }
            }
        }

        guard let startIndex = authorStartIndex else {
            return (trimmed, nil)
        }

        let title = String(trimmed[..<startIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
        let authorRange = trimmed.index(after: startIndex)..<trimmed.index(before: trimmed.endIndex)
        let author = String(trimmed[authorRange]).trimmingCharacters(in: .whitespacesAndNewlines)

        return (
            title.isEmpty ? nil : title,
            author.isEmpty ? nil : author
        )
    }

    /// Parses the metadata line for location and date
    private static func parseMetadata(_ line: String) -> (location: String?, date: Date?) {
        var location: String? = nil
        var date: Date? = nil

        // Extract location (page or Location)
        // Patterns: "Location 123-125", "Location 123", "page 42"
        if let locationMatch = line.range(of: #"(Location|page)\s+[\d\-]+"#, options: .regularExpression) {
            location = String(line[locationMatch])
        }

        // Extract date
        // Pattern: "Added on Day, Month DD, YYYY HH:MM:SS AM/PM"
        if let dateRange = line.range(of: "Added on ") {
            let dateString = String(line[dateRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)

            // Try multiple date formats
            let formatters = [
                "EEEE, MMMM d, yyyy h:mm:ss a",
                "EEEE, MMMM d, yyyy",
                "MMMM d, yyyy h:mm:ss a",
                "MMMM d, yyyy"
            ]

            for format in formatters {
                let formatter = DateFormatter()
                formatter.dateFormat = format
                formatter.locale = Locale(identifier: "en_US_POSIX")
                if let parsedDate = formatter.date(from: dateString) {
                    date = parsedDate
                    break
                }
            }
        }

        return (location, date)
    }

    /// Checks if a highlight likely already exists (for deduplication during import)
    static func isDuplicate(_ parsed: ParsedHighlight, existing: [Highlight]) -> Bool {
        let normalizedContent = parsed.content.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

        return existing.contains { highlight in
            let existingContent = highlight.content.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            return existingContent == normalizedContent
        }
    }
}
