import SwiftUI
import SwiftData
import UniformTypeIdentifiers

enum ImportSource: String, CaseIterable {
    case kindle = "Kindle"
    case readwise = "Readwise"

    var icon: String {
        switch self {
        case .kindle: return "book.closed"
        case .readwise: return "highlighter"
        }
    }

    var fileTypeDescription: String {
        switch self {
        case .kindle: return "My Clippings.txt"
        case .readwise: return "CSV export"
        }
    }

    var allowedContentTypes: [UTType] {
        switch self {
        case .kindle: return [.plainText]
        case .readwise: return [.commaSeparatedText, .plainText]
        }
    }
}

/// Unified parsed highlight for preview (used by both parsers)
struct ImportedHighlight: Identifiable {
    let id = UUID()
    let content: String
    let title: String?
    let author: String?
    let location: String?
    let date: Date?
    let tags: [String]
    let note: String?
}

struct ImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var existingHighlights: [Highlight]

    @State private var importSource: ImportSource = .kindle
    @State private var isImporting = false
    @State private var parsedHighlights: [ImportedHighlight] = []
    @State private var duplicatesInFile = 0
    @State private var importError: String?
    @State private var showingFilePicker = false
    @State private var importComplete = false
    @State private var importedCount = 0

    private var newHighlights: [ImportedHighlight] {
        parsedHighlights.filter { parsed in
            !isDuplicate(parsed, existing: existingHighlights)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                if importComplete {
                    importCompleteView
                } else if !parsedHighlights.isEmpty {
                    previewView
                } else {
                    selectFileView
                }
            }
            .navigationTitle("Import Highlights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(AppTheme.accent, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .fileImporter(
                isPresented: $showingFilePicker,
                allowedContentTypes: importSource.allowedContentTypes,
                allowsMultipleSelection: false
            ) { result in
                handleFileSelection(result)
            }
        }
    }

    // MARK: - Views

    private var selectFileView: some View {
        VStack(spacing: AppTheme.paddingLarge) {
            Spacer()

            // Source selector
            VStack(spacing: AppTheme.paddingMedium) {
                Text("SELECT SOURCE")
                    .font(AppTypography.captionMedium)
                    .foregroundColor(AppTheme.textTertiary)
                    .tracking(1)

                HStack(spacing: AppTheme.paddingMedium) {
                    ForEach(ImportSource.allCases, id: \.self) { source in
                        SourceButton(
                            source: source,
                            isSelected: importSource == source
                        ) {
                            importSource = source
                        }
                    }
                }
            }

            VStack(spacing: AppTheme.paddingMedium) {
                Image(systemName: importSource.icon)
                    .font(.system(size: 60))
                    .foregroundColor(AppTheme.accent)

                Text("Import from \(importSource.rawValue)")
                    .font(AppTypography.titleSmall)
                    .foregroundColor(AppTheme.textPrimary)

                Text("Select your \(importSource.fileTypeDescription) file")
                    .font(AppTypography.body)
                    .foregroundColor(AppTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }

            // Instructions
            instructionsView

            if let error = importError {
                Text(error)
                    .font(AppTypography.caption)
                    .foregroundColor(AppTheme.ratingForgot)
                    .multilineTextAlignment(.center)
                    .padding()
            }

            Spacer()

            Button {
                showingFilePicker = true
            } label: {
                Text("Select File")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isImporting)
        }
        .padding(AppTheme.paddingMedium)
    }

    @ViewBuilder
    private var instructionsView: some View {
        switch importSource {
        case .kindle:
            VStack(alignment: .leading, spacing: AppTheme.paddingSmall) {
                InstructionRow(number: 1, text: "Connect your Kindle via USB")
                InstructionRow(number: 2, text: "Open the Kindle drive in Files")
                InstructionRow(number: 3, text: "Find \"My Clippings.txt\" in documents")
                InstructionRow(number: 4, text: "Select the file to import")
            }
            .padding(AppTheme.paddingLarge)
            .cardStyle()

        case .readwise:
            VStack(alignment: .leading, spacing: AppTheme.paddingSmall) {
                InstructionRow(number: 1, text: "Go to readwise.io/export")
                InstructionRow(number: 2, text: "Click \"Export to CSV\"")
                InstructionRow(number: 3, text: "Download the file")
                InstructionRow(number: 4, text: "Select the file to import")
            }
            .padding(AppTheme.paddingLarge)
            .cardStyle()
        }
    }

    private var previewView: some View {
        VStack(spacing: 0) {
            // Stats header
            VStack(spacing: AppTheme.paddingSmall) {
                HStack {
                    StatBox(
                        title: "Found",
                        value: "\(parsedHighlights.count)",
                        color: AppTheme.accent
                    )
                    StatBox(
                        title: "New",
                        value: "\(newHighlights.count)",
                        color: AppTheme.ratingEasy
                    )
                    StatBox(
                        title: "Duplicates",
                        value: "\(parsedHighlights.count - newHighlights.count)",
                        color: AppTheme.textTertiary
                    )
                }

                if duplicatesInFile > 0 {
                    Text("\(duplicatesInFile) duplicates in file skipped")
                        .font(AppTypography.caption)
                        .foregroundColor(AppTheme.textTertiary)
                }
            }
            .padding(AppTheme.paddingMedium)
            .background(AppTheme.surface)

            // Highlight list
            if newHighlights.isEmpty {
                VStack(spacing: AppTheme.paddingMedium) {
                    Spacer()
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 40))
                        .foregroundColor(AppTheme.ratingEasy)

                    Text("All highlights already imported")
                        .font(AppTypography.body)
                        .foregroundColor(AppTheme.textSecondary)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: AppTheme.paddingMedium) {
                        ForEach(newHighlights) { highlight in
                            ImportPreviewCard(
                                highlight: highlight,
                                isSelected: true
                            )
                        }
                    }
                    .padding(AppTheme.paddingMedium)
                }
            }

            // Import button
            if !newHighlights.isEmpty {
                Button {
                    importHighlights()
                } label: {
                    Text("Import \(newHighlights.count) Highlights")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(AppTheme.paddingMedium)
            }
        }
    }

    private var importCompleteView: some View {
        VStack(spacing: AppTheme.paddingLarge) {
            Spacer()

            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 60))
                .foregroundColor(AppTheme.ratingEasy)

            VStack(spacing: AppTheme.paddingSmall) {
                Text("Import Complete")
                    .font(AppTypography.titleSmall)
                    .foregroundColor(AppTheme.textPrimary)

                Text("\(importedCount) highlights imported successfully")
                    .font(AppTypography.body)
                    .foregroundColor(AppTheme.textSecondary)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Text("Done")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(AppTheme.paddingMedium)
    }

    // MARK: - Actions

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else {
                importError = "No file selected"
                return
            }

            // Start accessing security-scoped resource
            guard url.startAccessingSecurityScopedResource() else {
                importError = "Unable to access the selected file"
                return
            }

            defer { url.stopAccessingSecurityScopedResource() }

            do {
                let content = try String(contentsOf: url, encoding: .utf8)

                switch importSource {
                case .kindle:
                    let result = KindleParser.parse(content)
                    parsedHighlights = result.highlights.map { parsed in
                        ImportedHighlight(
                            content: parsed.content,
                            title: parsed.title,
                            author: parsed.author,
                            location: parsed.location,
                            date: parsed.addedDate,
                            tags: [],
                            note: nil
                        )
                    }
                    duplicatesInFile = result.duplicatesSkipped

                case .readwise:
                    let result = ReadwiseParser.parse(content)
                    parsedHighlights = result.highlights.map { parsed in
                        ImportedHighlight(
                            content: parsed.content,
                            title: parsed.title,
                            author: parsed.author,
                            location: parsed.location,
                            date: parsed.highlightedAt,
                            tags: parsed.tags,
                            note: parsed.note
                        )
                    }
                    duplicatesInFile = result.duplicatesSkipped
                }

                importError = nil

                if parsedHighlights.isEmpty {
                    importError = "No highlights found in file. Make sure it's a valid \(importSource.fileTypeDescription) file."
                }
            } catch {
                importError = "Failed to read file: \(error.localizedDescription)"
            }

        case .failure(let error):
            importError = "Failed to select file: \(error.localizedDescription)"
        }
    }

    private func importHighlights() {
        let sourceType: SourceType = importSource == .kindle ? .kindle : .readwise

        for parsed in newHighlights {
            let highlight = Highlight(
                content: parsed.content,
                title: parsed.title,
                author: parsed.author,
                sourceType: sourceType,
                location: parsed.location,
                note: parsed.note,
                highlightedAt: parsed.date,
                tags: parsed.tags
            )

            modelContext.insert(highlight)
        }

        importedCount = newHighlights.count
        importComplete = true
    }

    private func isDuplicate(_ parsed: ImportedHighlight, existing: [Highlight]) -> Bool {
        let normalizedContent = parsed.content.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

        return existing.contains { highlight in
            let existingContent = highlight.content.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            return existingContent == normalizedContent
        }
    }
}

// MARK: - Supporting Views

struct SourceButton: View {
    let source: ImportSource
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: AppTheme.paddingSmall) {
                Image(systemName: source.icon)
                    .font(.title2)
                    .foregroundColor(isSelected ? AppTheme.accent : AppTheme.textSecondary)

                Text(source.rawValue)
                    .font(AppTypography.caption)
                    .foregroundColor(isSelected ? AppTheme.accent : AppTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(AppTheme.paddingMedium)
            .background(isSelected ? AppTheme.accentLight : AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? AppTheme.accent : AppTheme.border, lineWidth: isSelected ? 2 : 1)
            )
        }
    }
}

struct InstructionRow: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: AppTheme.paddingMedium) {
            Text("\(number)")
                .font(AppTypography.captionMedium)
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(AppTheme.accent)
                .clipShape(Circle())

            Text(text)
                .font(AppTypography.body)
                .foregroundColor(AppTheme.textPrimary)

            Spacer()
        }
    }
}

struct StatBox: View {
    let title: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(AppTypography.titleMedium)
                .foregroundColor(color)

            Text(title)
                .font(AppTypography.caption)
                .foregroundColor(AppTheme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(AppTheme.paddingMedium)
        .cardStyle()
    }
}

struct ImportPreviewCard: View {
    let highlight: ImportedHighlight
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.paddingSmall) {
            Text("\"\(highlight.content)\"")
                .font(AppTypography.quoteSmall)
                .foregroundColor(AppTheme.textPrimary)
                .lineLimit(3)

            HStack {
                if let author = highlight.author {
                    Text(author)
                        .font(AppTypography.caption)
                        .foregroundColor(AppTheme.textSecondary)
                }

                if let title = highlight.title {
                    Text("· \(title)")
                        .font(AppTypography.caption)
                        .foregroundColor(AppTheme.textTertiary)
                        .lineLimit(1)
                }

                Spacer()

                if let location = highlight.location {
                    Text(location)
                        .font(AppTypography.caption)
                        .foregroundColor(AppTheme.textTertiary)
                }
            }

            // Show tags if present
            if !highlight.tags.isEmpty {
                HStack(spacing: 4) {
                    ForEach(highlight.tags.prefix(3), id: \.self) { tag in
                        Text(tag)
                            .font(AppTypography.caption)
                            .foregroundColor(AppTheme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppTheme.accentLight)
                            .clipShape(Capsule())
                    }
                    if highlight.tags.count > 3 {
                        Text("+\(highlight.tags.count - 3)")
                            .font(AppTypography.caption)
                            .foregroundColor(AppTheme.textTertiary)
                    }
                }
            }
        }
        .padding(AppTheme.paddingMedium)
        .cardStyle()
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius)
                .stroke(isSelected ? AppTheme.accent : Color.clear, lineWidth: 2)
        )
    }
}

#Preview {
    ImportView()
        .modelContainer(for: Highlight.self, inMemory: true)
}
