import SwiftUI
import SwiftData

// MARK: - Aggregation Mode

enum AggregationMode: String, CaseIterable {
    case book = "Book"
    case author = "Author"
    case article = "Articles"
    case recent = "Recent"

    var icon: String {
        switch self {
        case .book: return "book.closed"
        case .author: return "person"
        case .article: return "globe"
        case .recent: return "clock"
        }
    }
}

enum SearchScope: String, CaseIterable, Identifiable {
    case all = "All"
    case book = "Book"
    case author = "Author"
    case content = "Content"

    var id: String { rawValue }
}

// MARK: - Group Model

struct HighlightGroup: Identifiable {
    let id: String
    let title: String
    let subtitle: String?
    let icon: String
    let highlights: [Highlight]
    var isFavorite: Bool

    var displayTitle: String {
        title.isEmpty ? "Unknown" : title
    }

    var firstLetter: String {
        let letter = displayTitle.prefix(1).uppercased()
        return letter.first?.isLetter == true ? letter : "#"
    }
}

// MARK: - Main View

struct HighlightListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.isSearching) private var isSearching
    @Query(sort: \Highlight.createdAt, order: .reverse) private var highlights: [Highlight]
    @Query private var favoriteSources: [FavoriteSource]

    @State private var searchText = ""
    @State private var debouncedSearchText = ""
    @State private var searchDebounceTask: Task<Void, Never>?
    @State private var aggregationMode: AggregationMode = .book
    @State private var selectedHighlight: Highlight? = nil
    @State private var expandedGroups: Set<String> = []
    @State private var isEditMode = false
    @State private var selectedForDeletion: Set<UUID> = []
    @State private var showingDeleteAlert = false
    @State private var searchScope: SearchScope = .all

    // Cached computed values (updated only when data changes)
    @State private var cachedGroups: [HighlightGroup] = []
    @State private var cachedSectionLetters: [String] = []
    @State private var cachedFilteredHighlights: [Highlight] = []

    private var filteredHighlights: [Highlight] {
        cachedFilteredHighlights
    }

    private var searchTokens: [String] {
        debouncedSearchText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .map { String($0).lowercased() }
    }

    private var highlightsMutationSignature: [String] {
        highlights.map { $0.id.uuidString }
    }

    private var favoriteSourcesSignature: [String] {
        favoriteSources.map { favorite in
            "\(favorite.title)|\(favorite.author ?? "")"
        }
    }

    private var searchSummaryText: String {
        if highlights.isEmpty {
            return "No highlights yet"
        }

        if searchTokens.isEmpty {
            return "\(visibleHighlights.count) highlight" + (visibleHighlights.count == 1 ? "" : "s")
        }

        let total = visibleHighlights.count
        if total == 0 {
            return "No matches for “\(debouncedSearchText)”"
        }
        return "\(total) result" + (total == 1 ? "" : "s") + " for “\(debouncedSearchText)”"
    }

    private var hasSearchInput: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasHighlights: Bool {
        !highlights.isEmpty
    }

    // MARK: - Grouping Functions

    private func groupByBook() -> [HighlightGroup] {
        let favoriteSet = Set(favoriteSources.filter { $0.author == nil }.map { $0.title })

        let grouped = Dictionary(grouping: filteredHighlights) { $0.title ?? "" }

        var result = grouped.map { (title, highlights) -> HighlightGroup in
            let first = highlights.first!
            return HighlightGroup(
                id: "book:\(title)",
                title: title,
                subtitle: first.author,
                icon: first.sourceType.icon,
                highlights: highlights.sorted { $0.createdAt > $1.createdAt },
                isFavorite: favoriteSet.contains(title)
            )
        }

        result.sort { a, b in
            if a.isFavorite != b.isFavorite { return a.isFavorite }
            if a.title.isEmpty { return false }
            if b.title.isEmpty { return true }
            return a.displayTitle.localizedCaseInsensitiveCompare(b.displayTitle) == .orderedAscending
        }

        return result
    }

    private func groupByAuthor() -> [HighlightGroup] {
        let favoriteSet = Set(favoriteSources.filter { $0.author != nil }.map { $0.author! })

        let grouped = Dictionary(grouping: filteredHighlights) { $0.author ?? "" }

        var result = grouped.map { (author, highlights) -> HighlightGroup in
            let bookCount = Set(highlights.compactMap { $0.title }).count
            return HighlightGroup(
                id: "author:\(author)",
                title: author,
                subtitle: "\(bookCount) book\(bookCount == 1 ? "" : "s")",
                icon: "person",
                highlights: highlights.sorted { $0.createdAt > $1.createdAt },
                isFavorite: favoriteSet.contains(author)
            )
        }

        result.sort { a, b in
            if a.isFavorite != b.isFavorite { return a.isFavorite }
            if a.title.isEmpty { return false }
            if b.title.isEmpty { return true }
            return a.displayTitle.localizedCaseInsensitiveCompare(b.displayTitle) == .orderedAscending
        }

        return result
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            List {
                if !isSearching && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        aggregationPicker
                    } footer: {
                        Text(searchSummaryText)
                            .font(AppTypography.caption)
                            .foregroundColor(AppTheme.textSecondary)
                    }
                }

                if filteredHighlights.isEmpty {
                    emptyStateRow
                } else if aggregationMode == .recent {
                    recentSection
                } else {
                    groupedSections
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEditMode ? "Done" : "Select") {
                        isEditMode.toggle()
                        if !isEditMode {
                            selectedForDeletion.removeAll()
                        }
                    }
                    .disabled(!hasHighlights)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if isEditMode && !selectedForDeletion.isEmpty {
                    deleteButton
                }
            }
            .sheet(item: $selectedHighlight) { highlight in
                HighlightDetailView(highlight: highlight)
            }
            .alert("Delete \(selectedForDeletion.count) Highlights?", isPresented: $showingDeleteAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) { deleteSelected() }
            } message: {
                Text("This action cannot be undone.")
            }
            .task {
                refreshLibraryCaches()
            }
            .onChange(of: highlights.count) {
                refreshLibraryCaches()
            }
            .onChange(of: highlightsMutationSignature) {
                refreshLibraryCaches()
            }
            .onChange(of: aggregationMode) {
                refreshLibraryCaches()
            }
            .onChange(of: searchText) {
                debounceSearch()
            }
            .onChange(of: searchScope) {
                refreshLibraryCaches()
            }
            .onChange(of: favoriteSourcesSignature) {
                refreshLibraryCaches()
            }
            .onAppear {
                debouncedSearchText = searchText
            }
        }
        .searchable(text: $searchText, placement: .automatic, prompt: "Search quotes, titles, authors")
        .searchScopes($searchScope) {
            ForEach(SearchScope.allCases) { scope in
                Text(scope.rawValue)
            }
        }
    }

    private func refreshLibraryCaches() {
        rebuildFilteredHighlights()
        rebuildGroups()
    }

    private func debounceSearch() {
        searchDebounceTask?.cancel()
        let text = searchText
        searchDebounceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            if !Task.isCancelled, text == searchText {
                debouncedSearchText = text
                refreshLibraryCaches()
            }
        }
    }

    private func rebuildFilteredHighlights() {
        guard !searchTokens.isEmpty else {
            cachedFilteredHighlights = highlights
            return
        }

        cachedFilteredHighlights = highlights.filter { highlight in
            let haystack: String = {
                switch searchScope {
                case .all:
                    return [
                        highlight.content,
                        highlight.title ?? "",
                        highlight.author ?? "",
                        highlight.tags.joined(separator: " ")
                    ].joined(separator: " ")
                case .book:
                    return highlight.title ?? ""
                case .author:
                    return highlight.author ?? ""
                case .content:
                    return highlight.content
                }
            }()

            let normalizedHaystack = haystack.lowercased()
            return searchTokens.allSatisfy { token in
                normalizedHaystack.localizedCaseInsensitiveContains(token)
            }
        }
    }

    private func rebuildGroups() {
        switch aggregationMode {
        case .book:
            cachedGroups = groupByBook()
        case .author:
            cachedGroups = groupByAuthor()
        case .article:
            cachedGroups = groupByArticle()
        case .recent:
            cachedGroups = []
        }
        rebuildSectionLetters()
    }

    private var visibleHighlights: [Highlight] {
        if aggregationMode == .article {
            return filteredHighlights.filter { isArticleHighlight($0) }
        }
        return filteredHighlights
    }

    private func rebuildSectionLetters() {
        guard aggregationMode != .recent else {
            cachedSectionLetters = []
            return
        }
        var letters: [String] = []
        let hasStarred = cachedGroups.contains { $0.isFavorite }
        if hasStarred {
            letters.append("★")
        }
        var seen = Set<String>()
        for group in cachedGroups where !group.isFavorite {
            let letter = group.firstLetter
            if !seen.contains(letter) {
                seen.insert(letter)
                letters.append(letter)
            }
        }
        cachedSectionLetters = letters
    }

    // MARK: - Sections

    private var aggregationPicker: some View {
        Picker("View", selection: $aggregationMode) {
            ForEach(AggregationMode.allCases, id: \.self) { mode in
                Text(mode.rawValue).tag(mode)
            }
        }
        .pickerStyle(.segmented)
    }

    private var emptyStateRow: some View {
        ContentUnavailableView {
            Label("No highlights yet", systemImage: "text.quote")
        } description: {
            Text(hasSearchInput ? searchSummaryText : "Add your first highlight or import from Kindle")
        }
        .listRowBackground(Color.clear)
    }

    private var recentSection: some View {
        Section {
            ForEach(visibleHighlights) { highlight in
                recentHighlightRow(highlight)
            }
        }
    }

    @ViewBuilder
    private var groupedSections: some View {
        ForEach(cachedSectionLetters, id: \.self) { letter in
            Section(header: Text(letter)) {
                ForEach(groupsForLetter(letter)) { group in
                    groupDisclosureRow(group)
                }
            }
        }
    }

    private func groupExpandedBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { expandedGroups.contains(id) },
            set: { isExpanded in
                if isExpanded {
                    expandedGroups.insert(id)
                } else {
                    expandedGroups.remove(id)
                }
            }
        )
    }

    private func groupDisclosureRow(_ group: HighlightGroup) -> some View {
        DisclosureGroup(isExpanded: groupExpandedBinding(group.id)) {
            ForEach(group.highlights) { highlight in
                highlightRow(highlight)
            }
        } label: {
            groupRowContent(group)
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }

    private func groupRowContent(_ group: HighlightGroup) -> some View {
        let canFavoriteGroup = group.id.hasPrefix("book:") || group.id.hasPrefix("author:")

        HStack(spacing: 12) {
            Image(systemName: group.icon)
                .font(.body)
                .foregroundColor(AppTheme.accent)
                .frame(width: 28, height: 28)
                .background(AppTheme.accent.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(group.displayTitle)
                        .font(AppTypography.labelMedium)
                        .foregroundColor(AppTheme.textPrimary)
                        .lineLimit(1)
                    if group.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.caption)
                            .foregroundColor(.pink)
                    }
                }
                if let subtitle = group.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(AppTypography.caption)
                        .foregroundColor(AppTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text("\(group.highlights.count)")
                .font(AppTypography.caption)
                .foregroundColor(AppTheme.textTertiary)

            if canFavoriteGroup {
                Button { toggleGroupFavorite(group) } label: {
                    Image(systemName: group.isFavorite ? "heart.fill" : "heart")
                        .foregroundColor(group.isFavorite ? .pink : AppTheme.textTertiary)
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private func groupByArticle() -> [HighlightGroup] {
        let articleHighlights = filteredHighlights.filter { isArticleHighlight($0) }
        let grouped = Dictionary(grouping: articleHighlights) { highlight in
            articleTitle(for: highlight)
        }

        let result = grouped.map { (title, highlights) -> HighlightGroup in
            let first = highlights.first!
            return HighlightGroup(
                id: "article:\(title)",
                title: title,
                subtitle: articleSubtitle(for: first),
                icon: AggregationMode.article.icon,
                highlights: highlights.sorted { $0.createdAt > $1.createdAt },
                isFavorite: false
            )
        }

        return result.sorted { a, b in
            if a.title.isEmpty { return false }
            if b.title.isEmpty { return true }
            return a.displayTitle.localizedCaseInsensitiveCompare(b.displayTitle) == .orderedAscending
        }
    }

    private func isArticleHighlight(_ highlight: Highlight) -> Bool {
        if highlight.sourceType == .web {
            return true
        }
        if let urlString = highlight.sourceURL, URL(string: urlString) != nil {
            return true
        }
        return false
    }

    private func articleTitle(for highlight: Highlight) -> String {
        if let title = highlight.title?.trimmingCharacters(in: .whitespacesAndNewlines),
           !title.isEmpty {
            return title
        }
        if let urlString = highlight.sourceURL,
           let host = URL(string: urlString)?.host {
            return host.replacingOccurrences(of: "www.", with: "")
        }
        return "Article"
    }

    private func articleSubtitle(for highlight: Highlight) -> String? {
        if let urlString = highlight.sourceURL,
           let host = URL(string: urlString)?.host {
            return host.replacingOccurrences(of: "www.", with: "")
        }
        if let author = highlight.author?.trimmingCharacters(in: .whitespacesAndNewlines),
           !author.isEmpty {
            return author
        }
        return nil
    }

    private func recentHighlightRow(_ highlight: Highlight) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if isEditMode {
                Button { toggleSelection(highlight) } label: {
                    Image(systemName: selectedForDeletion.contains(highlight.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundColor(selectedForDeletion.contains(highlight.id) ? AppTheme.accent : AppTheme.textTertiary)
                }
                .padding(.top, 2)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(highlight.content)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineSpacing(2)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    if highlight.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundColor(.pink)
                    }
                    Text(highlight.attribution)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Text(highlight.timeAgo)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            if !isEditMode {
                Button { SpacedRepetition.toggleFavorite(highlight) } label: {
                    Image(systemName: highlight.isFavorite ? "heart.fill" : "heart")
                        .foregroundColor(highlight.isFavorite ? .pink : AppTheme.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .contentShape(Rectangle())
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if !isEditMode {
                Button {
                    SpacedRepetition.toggleFavorite(highlight)
                } label: {
                    Label(
                        highlight.isFavorite ? "Unfavorite" : "Favorite",
                        systemImage: highlight.isFavorite ? "heart.slash" : "heart"
                    )
                }
                .tint(.pink)
            }
        }
        .onTapGesture {
            if isEditMode {
                toggleSelection(highlight)
            } else {
                selectedHighlight = highlight
            }
        }
    }

    private func groupsForLetter(_ letter: String) -> [HighlightGroup] {
        if letter == "★" {
            return cachedGroups.filter { $0.isFavorite }
        }
        return cachedGroups.filter { !$0.isFavorite && $0.firstLetter == letter }
    }

    // MARK: - Highlight Row (in group)

    private func highlightRow(_ highlight: Highlight) -> some View {
        HStack(alignment: .top, spacing: AppTheme.paddingMedium) {
            if isEditMode {
                Button { toggleSelection(highlight) } label: {
                    Image(systemName: selectedForDeletion.contains(highlight.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundColor(selectedForDeletion.contains(highlight.id) ? AppTheme.accent : AppTheme.textTertiary)
                }
                .padding(.top, 4)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(highlight.content)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineSpacing(2)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    if highlight.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundColor(.pink)
                    }
                    Text(highlight.timeAgo)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            Button { SpacedRepetition.toggleFavorite(highlight) } label: {
                Image(systemName: highlight.isFavorite ? "heart.fill" : "heart")
                    .foregroundColor(highlight.isFavorite ? .pink : AppTheme.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 32, bottom: 6, trailing: 16))
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if !isEditMode {
                Button {
                    SpacedRepetition.toggleFavorite(highlight)
                } label: {
                    Label(
                        highlight.isFavorite ? "Unfavorite" : "Favorite",
                        systemImage: highlight.isFavorite ? "heart.slash" : "heart"
                    )
                }
                .tint(.pink)
            }
        }
        .onTapGesture {
            if isEditMode {
                toggleSelection(highlight)
            } else {
                selectedHighlight = highlight
            }
        }
    }

    // MARK: - Delete Button

    private var deleteButton: some View {
        Button { showingDeleteAlert = true } label: {
            HStack {
                Image(systemName: "trash")
                Text("Delete \(selectedForDeletion.count) Selected")
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(Color.red)
            .foregroundColor(.white)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .padding(AppTheme.paddingMedium)
    }

    // MARK: - Actions

    private func toggleSelection(_ highlight: Highlight) {
        if selectedForDeletion.contains(highlight.id) {
            selectedForDeletion.remove(highlight.id)
        } else {
            selectedForDeletion.insert(highlight.id)
        }
    }

    private func toggleGroupFavorite(_ group: HighlightGroup) {
        let isBook = group.id.hasPrefix("book:")
        let key = isBook ? group.title : group.title // title is author for author groups

        if group.isFavorite {
            if let existing = favoriteSources.first(where: {
                isBook ? ($0.title == key && $0.author == nil) : ($0.author == key)
            }) {
                modelContext.delete(existing)
            }
        } else {
            let favorite = FavoriteSource(
                title: isBook ? key : "",
                author: isBook ? nil : key
            )
            modelContext.insert(favorite)
        }
    }

    private func deleteSelected() {
        let toDelete = highlights.filter { selectedForDeletion.contains($0.id) }
        for highlight in toDelete {
            modelContext.delete(highlight)
        }
        selectedForDeletion.removeAll()
        isEditMode = false
    }
}

#Preview {
    HighlightListView()
        .modelContainer(for: [Highlight.self, FavoriteSource.self], inMemory: true)
}
