import SwiftUI
import SwiftData

struct AddHighlightView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var content = ""
    @State private var title = ""
    @State private var author = ""
    @State private var manualSourceType: SourceType = .kindle
    @State private var tagInput = ""
    @State private var tags: [String] = []
    @State private var validationMessage: String?

    @State private var showingSuccess = false
    @State private var showingImport = false

    private let manualSourceOptions: [SourceType] = [.kindle, .web, .manual]

    var body: some View {
        NavigationStack {
            VStack(spacing: AppTheme.paddingMedium) {
                quickActionsRow
                highlightEntryCard
                sourceDropdownRow
                metadataCard
                tagsRow

                if let message = validationMessage {
                    Text(message)
                        .font(AppTypography.caption)
                        .foregroundColor(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text("Tip: keep highlights concise for easier review.")
                    .font(AppTypography.caption)
                    .foregroundColor(AppTheme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)
            }
            .padding(AppTheme.paddingMedium)
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Add")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        saveHighlight()
                    }
                    .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .sheet(isPresented: $showingImport) {
                ImportView()
            }
            .alert("Highlight Added", isPresented: $showingSuccess) {
                Button("OK") {
                    resetForm()
                }
            } message: {
                Text("Your highlight has been saved.")
            }
        }
    }

    // MARK: - Views

    private var quickActionsRow: some View {
        HStack(spacing: AppTheme.paddingSmall) {
            Button {
                showingImport = true
            } label: {
                Label("Import", systemImage: "square.and.arrow.down")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                pasteFromClipboard()
            } label: {
                Label("Paste", systemImage: "doc.on.clipboard")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private var highlightEntryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Highlight")
                .font(AppTypography.caption)
                .foregroundColor(AppTheme.textSecondary)

            TextEditor(text: $content)
                .font(AppTypography.body)
                .frame(height: 110)
                .scrollContentBackground(.hidden)
                .padding(AppTheme.paddingSmall)
                .background(AppTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var sourceDropdownRow: some View {
        HStack {
            Text("Source")
                .font(AppTypography.caption)
                .foregroundColor(AppTheme.textSecondary)
            Spacer()
            Picker("Source", selection: $manualSourceType) {
                ForEach(manualSourceOptions, id: \.self) { option in
                    Text(option.rawValue.capitalized).tag(option)
                }
            }
            .pickerStyle(.menu)
        }
        .padding(.horizontal, AppTheme.paddingSmall)
        .padding(.vertical, 10)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var metadataCard: some View {
        VStack(spacing: 0) {
            LabeledContent("Title") {
                TextField("Book or article", text: $title)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.vertical, 8)

            Divider()

            LabeledContent("Author") {
                TextField("Author", text: $author)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.vertical, 8)
        }
        .padding(.horizontal, AppTheme.paddingSmall)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var tagsRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tags")
                .font(AppTypography.caption)
                .foregroundColor(AppTheme.textSecondary)

            HStack(spacing: AppTheme.paddingSmall) {
                TextField("Add tag", text: $tagInput)
                    .font(AppTypography.body)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.done)
                    .onSubmit { addTag() }

                Button {
                    addTag()
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundColor(tagInput.isEmpty ? AppTheme.textTertiary : AppTheme.accent)
                }
                .disabled(tagInput.isEmpty)
            }

            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppTheme.paddingSmall) {
                        ForEach(tags, id: \.self) { tag in
                            TagChip(tag: tag) {
                                tags.removeAll { $0 == tag }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func pasteFromClipboard() {
        if let text = UIPasteboard.general.string {
            content = text
        }
    }

    private func addTag() {
        let tag = tagInput.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !tag.isEmpty && !tags.contains(tag) {
            tags.append(tag)
        }
        tagInput = ""
    }

    private func saveHighlight() {
        let trimmedContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedContent.isEmpty else {
            validationMessage = "Please enter highlight text before saving."
            return
        }

        let selectedSource = manualSourceType

        let highlight = Highlight(
            content: trimmedContent,
            title: title.isEmpty ? nil : title,
            author: author.isEmpty ? nil : author,
            sourceType: selectedSource,
            tags: tags
        )

        modelContext.insert(highlight)
        validationMessage = nil
        showingSuccess = true
    }

    private func resetForm() {
        content = ""
        title = ""
        author = ""
        manualSourceType = .kindle
        tagInput = ""
        tags = []
    }

    private func sourceTypeChip(_ sourceType: SourceType) -> some View {
        let isSelected = sourceType == manualSourceType
        return HStack(spacing: 6) {
            Image(systemName: sourceType.icon)
            Text(sourceType.rawValue)
        }
        .font(AppTypography.labelMedium)
        .foregroundColor(isSelected ? .white : AppTheme.textSecondary)
        .padding(.horizontal, AppTheme.paddingSmall)
        .padding(.vertical, 8)
        .background(isSelected ? AppTheme.accent : AppTheme.surface)
        .clipShape(Capsule())
    }
}

// MARK: - Supporting Views

struct QuickActionButton: View {
    let icon: String
    let title: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: AppTheme.paddingSmall) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(color)

                Text(title)
                    .font(AppTypography.caption)
                    .foregroundColor(AppTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(AppTheme.paddingMedium)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(AppTheme.border, lineWidth: 1)
            )
        }
    }
}

struct FormTextField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var keyboardType: UIKeyboardType = .default

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.paddingSmall) {
            Text(label)
                .font(AppTypography.labelMedium)
                .foregroundColor(AppTheme.textSecondary)

            TextField(placeholder, text: $text)
                .font(AppTypography.body)
                .keyboardType(keyboardType)
        }
        .padding(AppTheme.paddingMedium)
    }
}

struct TagChip: View {
    let tag: String
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(tag)
                .font(AppTypography.caption)

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.caption2)
            }
        }
        .foregroundColor(AppTheme.accent)
        .padding(.horizontal, AppTheme.paddingSmall)
        .padding(.vertical, 4)
        .background(AppTheme.accentLight)
        .clipShape(Capsule())
    }
}

#Preview {
    AddHighlightView()
        .modelContainer(for: Highlight.self, inMemory: true)
}
