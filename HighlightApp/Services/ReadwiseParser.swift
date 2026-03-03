import Foundation

/// Parser for Readwise CSV export format
struct ReadwiseParser {

    struct ParsedHighlight {
        let content: String
        let title: String?
        let author: String?
        let note: String?
        let tags: [String]
        let location: String?
        let highlightedAt: Date?
    }

    struct ParseResult {
        let highlights: [ParsedHighlight]
        let errors: [String]
        let duplicatesSkipped: Int
    }

    /// Parses the Readwise CSV export content
    /// - Parameter content: The raw CSV content
    /// - Returns: ParseResult with highlights, errors, and duplicate count
    static func parse(_ content: String) -> ParseResult {
        var highlights: [ParsedHighlight] = []
        var errors: [String] = []
        var seenContent: Set<String> = []
        var duplicatesSkipped = 0

        let rows = parseCSV(content)

        guard rows.count > 1 else {
            return ParseResult(highlights: [], errors: ["No data rows found in CSV"], duplicatesSkipped: 0)
        }

        // First row is header
        let header = rows[0]
        let columnIndex = buildColumnIndex(header)

        // Process data rows
        for (index, row) in rows.dropFirst().enumerated() {
            guard let highlight = parseRow(row, columnIndex: columnIndex) else {
                if row.count > 1 {
                    errors.append("Failed to parse row \(index + 2)")
                }
                continue
            }

            // Check for duplicates based on content
            let normalizedContent = highlight.content.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if seenContent.contains(normalizedContent) {
                duplicatesSkipped += 1
                continue
            }
            seenContent.insert(normalizedContent)
            highlights.append(highlight)
        }

        return ParseResult(
            highlights: highlights,
            errors: errors,
            duplicatesSkipped: duplicatesSkipped
        )
    }

    /// Parses CSV content handling quoted fields with commas, newlines, and escaped quotes
    private static func parseCSV(_ content: String) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var insideQuotes = false
        let chars = Array(content)
        var i = 0

        while i < chars.count {
            let char = chars[i]

            if insideQuotes {
                if char == "\"" {
                    // Check if this is an escaped quote ("") or end of field
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        // Escaped quote - add single quote and skip next
                        currentField.append("\"")
                        i += 2
                        continue
                    } else {
                        // End of quoted field
                        insideQuotes = false
                        i += 1
                        continue
                    }
                } else if char == "\r\n" || char == "\r" {
                    // Normalize CRLF or CR to LF inside quoted fields
                    currentField.append("\n")
                    i += 1
                    continue
                } else {
                    // Regular character inside quotes (including newlines)
                    currentField.append(char)
                    i += 1
                    continue
                }
            }

            // Not inside quotes
            if char == "\"" {
                // Start of quoted field
                insideQuotes = true
                i += 1
            } else if char == "," {
                // End of field
                currentRow.append(currentField)
                currentField = ""
                i += 1
            } else if char == "\r\n" || char == "\n" || char == "\r" {
                // End of row (handles CRLF as single grapheme, LF, or CR)
                currentRow.append(currentField)
                if !currentRow.isEmpty && currentRow.contains(where: { !$0.isEmpty }) {
                    rows.append(currentRow)
                }
                currentRow = []
                currentField = ""
                i += 1
            } else {
                currentField.append(char)
                i += 1
            }
        }

        // Handle last field and row
        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            if currentRow.contains(where: { !$0.isEmpty }) {
                rows.append(currentRow)
            }
        }

        return rows
    }

    /// Builds a column name to index mapping from header row
    private static func buildColumnIndex(_ header: [String]) -> [String: Int] {
        var index: [String: Int] = [:]
        for (i, column) in header.enumerated() {
            let normalized = column.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            index[normalized] = i
        }
        return index
    }

    /// Parses a single row into a highlight
    private static func parseRow(_ row: [String], columnIndex: [String: Int]) -> ParsedHighlight? {
        // Get highlight content (required)
        guard let contentIndex = columnIndex["highlight"],
              contentIndex < row.count else {
            return nil
        }

        let content = row[contentIndex].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return nil }

        // Get optional fields
        let title = getField(row, columnIndex, "book title")
        let author = getField(row, columnIndex, "book author")
        let note = getField(row, columnIndex, "note")
        let tagsString = getField(row, columnIndex, "tags")
        let locationType = getField(row, columnIndex, "location type")
        let locationValue = getField(row, columnIndex, "location")
        let highlightedAtString = getField(row, columnIndex, "highlighted at")

        // Parse tags (comma-separated)
        let tags: [String]
        if let tagsString = tagsString, !tagsString.isEmpty {
            tags = tagsString.components(separatedBy: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        } else {
            tags = []
        }

        // Format location
        let location: String?
        if let locationType = locationType, let locationValue = locationValue, !locationValue.isEmpty {
            location = "\(locationType.capitalized) \(locationValue)"
        } else if let locationValue = locationValue, !locationValue.isEmpty {
            location = locationValue
        } else {
            location = nil
        }

        // Parse date
        let highlightedAt = parseDate(highlightedAtString)

        return ParsedHighlight(
            content: content,
            title: title,
            author: author,
            note: note,
            tags: tags,
            location: location,
            highlightedAt: highlightedAt
        )
    }

    /// Safely gets a field value from the row
    private static func getField(_ row: [String], _ columnIndex: [String: Int], _ column: String) -> String? {
        guard let index = columnIndex[column], index < row.count else {
            return nil
        }
        let value = row[index].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    /// Parses the Readwise date format (ISO 8601 with timezone)
    private static func parseDate(_ dateString: String?) -> Date? {
        guard let dateString = dateString, !dateString.isEmpty else {
            return nil
        }

        // Readwise formats:
        // "2025-12-15 03:25:27+00:00" (without microseconds)
        // "2022-08-28 09:41:46.799006+00:00" (with microseconds)
        let formats = [
            "yyyy-MM-dd HH:mm:ss.SSSSSSxxxxx", // With microseconds and timezone
            "yyyy-MM-dd HH:mm:ssxxxxx",         // With timezone offset
            "yyyy-MM-dd HH:mm:ss.SSSSSS",       // With microseconds, no timezone
            "yyyy-MM-dd HH:mm:ss",              // Without timezone
            "yyyy-MM-dd"                        // Date only
        ]

        for format in formats {
            let formatter = DateFormatter()
            formatter.dateFormat = format
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "UTC")
            if let date = formatter.date(from: dateString) {
                return date
            }
        }

        // Try ISO8601 formatter as fallback
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return isoFormatter.date(from: dateString)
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
