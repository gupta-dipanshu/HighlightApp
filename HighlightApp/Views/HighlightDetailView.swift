import SwiftUI
import SwiftData

struct HighlightDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var highlight: Highlight

    @State private var isEditing = false
    @State private var editedContent: String = ""
    @State private var editedTitle: String = ""
    @State private var editedAuthor: String = ""

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: AppTheme.paddingLarge) {
                        // Main highlight card
                        highlightContentCard

                        // Note section (if exists)
                        noteSection

                        // Metadata section
                        metadataSection

                        // Spaced repetition info
                        if highlight.reviewCount > 0 {
                            reviewStatsSection
                        }

                        // Tags section
                        if !highlight.tags.isEmpty {
                            tagsSection
                        }

                        Spacer(minLength: 100)
                    }
                    .padding(AppTheme.paddingMedium)
                }
            }
            .navigationTitle("Highlight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(AppTheme.accent, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            startEditing()
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }

                        Button {
                            copyToClipboard()
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                        }

                        ShareLink(item: shareText) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }

                        Divider()

                        Button(role: .destructive) {
                            deleteHighlight()
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $isEditing) {
                editSheet
            }
        }
    }

    // MARK: - Views

    private var highlightContentCard: some View {
        VStack(alignment: .leading, spacing: AppTheme.paddingMedium) {
            Text("\"\(highlight.content)\"")
                .font(AppTypography.quote)
                .foregroundColor(AppTheme.textPrimary)
                .textSelection(.enabled)

            Divider()
                .background(AppTheme.divider)

            // Attribution
            VStack(alignment: .leading, spacing: 4) {
                if let author = highlight.author, !author.isEmpty {
                    Text(author)
                        .font(AppTypography.bodyMedium)
                        .foregroundColor(AppTheme.textPrimary)
                }
                if let title = highlight.title, !title.isEmpty {
                    Text(title)
                        .font(AppTypography.body)
                        .foregroundColor(AppTheme.textSecondary)
                        .italic()
                }
            }
        }
        .padding(AppTheme.paddingLarge)
        .cardStyle()
    }

    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.paddingMedium) {
            SectionHeader(title: "Details")

            VStack(spacing: 0) {
                MetadataRow(
                    icon: highlight.sourceType.icon,
                    label: "Source",
                    value: highlight.sourceType.rawValue
                )

                if let location = highlight.location {
                    Divider().background(AppTheme.divider)
                    MetadataRow(
                        icon: "bookmark",
                        label: "Location",
                        value: location
                    )
                }

                if let url = highlight.sourceURL {
                    Divider().background(AppTheme.divider)
                    MetadataRow(
                        icon: "link",
                        label: "URL",
                        value: url
                    )
                }

                if let highlightedAt = highlight.highlightedAt {
                    Divider().background(AppTheme.divider)
                    MetadataRow(
                        icon: "highlighter",
                        label: "Highlighted",
                        value: highlightedAt.formatted(date: .abbreviated, time: .shortened)
                    )
                }

                Divider().background(AppTheme.divider)
                MetadataRow(
                    icon: "calendar",
                    label: "Added",
                    value: highlight.createdAt.formatted(date: .abbreviated, time: .shortened)
                )
            }
            .padding(AppTheme.paddingMedium)
            .cardStyle()
        }
    }

    @ViewBuilder
    private var noteSection: some View {
        if let note = highlight.note, !note.isEmpty {
            VStack(alignment: .leading, spacing: AppTheme.paddingMedium) {
                SectionHeader(title: "Note")

                Text(note)
                    .font(AppTypography.body)
                    .foregroundColor(AppTheme.textSecondary)
                    .padding(AppTheme.paddingMedium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardStyle()
            }
        }
    }

    private var reviewStatsSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.paddingMedium) {
            SectionHeader(title: "Review Stats")

            VStack(spacing: 0) {
                MetadataRow(
                    icon: "arrow.clockwise",
                    label: "Reviews",
                    value: "\(highlight.reviewCount)"
                )

                Divider().background(AppTheme.divider)

                MetadataRow(
                    icon: "clock",
                    label: "Last Reviewed",
                    value: highlight.lastReviewedAt?.formatted(date: .abbreviated, time: .omitted) ?? "Never"
                )

                Divider().background(AppTheme.divider)

                MetadataRow(
                    icon: "calendar.badge.clock",
                    label: "Next Review",
                    value: SpacedRepetition.nextReviewDescription(for: highlight)
                )

                Divider().background(AppTheme.divider)

                MetadataRow(
                    icon: "star",
                    label: "Status",
                    value: highlight.isFavorite ? "Favorite" : (highlight.isMastered ? "Mastered" : "Normal")
                )
            }
            .padding(AppTheme.paddingMedium)
            .cardStyle()
        }
    }

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.paddingMedium) {
            SectionHeader(title: "Tags")

            FlowLayout(spacing: AppTheme.paddingSmall) {
                ForEach(highlight.tags, id: \.self) { tag in
                    Text(tag)
                        .font(AppTypography.caption)
                        .foregroundColor(AppTheme.accent)
                        .padding(.horizontal, AppTheme.paddingMedium)
                        .padding(.vertical, AppTheme.paddingSmall)
                        .background(AppTheme.accentLight)
                        .clipShape(Capsule())
                }
            }
        }
    }

    private var editSheet: some View {
        NavigationStack {
            Form {
                Section("Content") {
                    TextEditor(text: $editedContent)
                        .frame(minHeight: 150)
                        .font(AppTypography.body)
                }

                Section("Source") {
                    TextField("Title", text: $editedTitle)
                    TextField("Author", text: $editedAuthor)
                }
            }
            .navigationTitle("Edit Highlight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        isEditing = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveEdits()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - Computed Properties

    private var shareText: String {
        var text = "\"\(highlight.content)\""
        if let author = highlight.author, !author.isEmpty {
            text += "\n— \(author)"
        }
        if let title = highlight.title, !title.isEmpty {
            text += ", \(title)"
        }
        return text
    }

    // MARK: - Actions

    private func startEditing() {
        editedContent = highlight.content
        editedTitle = highlight.title ?? ""
        editedAuthor = highlight.author ?? ""
        isEditing = true
    }

    private func saveEdits() {
        highlight.content = editedContent
        highlight.title = editedTitle.isEmpty ? nil : editedTitle
        highlight.author = editedAuthor.isEmpty ? nil : editedAuthor
        isEditing = false
    }

    private func copyToClipboard() {
        UIPasteboard.general.string = shareText
    }

    private func deleteHighlight() {
        modelContext.delete(highlight)
        dismiss()
    }
}

// MARK: - Supporting Views

struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(AppTypography.captionMedium)
            .foregroundColor(AppTheme.textTertiary)
            .tracking(1)
    }
}

struct MetadataRow: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        HStack {
            Image(systemName: icon)
                .font(.caption)
                .foregroundColor(AppTheme.textTertiary)
                .frame(width: 20)

            Text(label)
                .font(AppTypography.body)
                .foregroundColor(AppTheme.textSecondary)

            Spacer()

            Text(value)
                .font(AppTypography.body)
                .foregroundColor(AppTheme.textPrimary)
                .lineLimit(1)
        }
        .padding(.vertical, AppTheme.paddingSmall)
    }
}

// Simple flow layout for tags
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)

        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + result.positions[index].x,
                                      y: bounds.minY + result.positions[index].y),
                          proposal: .unspecified)
        }
    }

    private func arrangeSubviews(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxWidth: CGFloat = 0

        let maxContainerWidth = proposal.width ?? .infinity

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)

            if currentX + size.width > maxContainerWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }

            positions.append(CGPoint(x: currentX, y: currentY))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            maxWidth = max(maxWidth, currentX)
        }

        return (CGSize(width: maxWidth, height: currentY + lineHeight), positions)
    }
}

#Preview {
    let highlight = Highlight(
        content: "The best time to plant a tree was 20 years ago. The second best time is now.",
        title: "Chinese Proverb",
        author: nil,
        sourceType: .manual
    )
    return HighlightDetailView(highlight: highlight)
        .modelContainer(for: Highlight.self, inMemory: true)
}
