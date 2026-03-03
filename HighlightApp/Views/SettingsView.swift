import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var highlights: [Highlight]
    @Query(sort: \ReviewStats.date, order: .reverse) private var reviewStats: [ReviewStats]
    @StateObject private var syncManager = SyncManager.shared

    @State private var notificationsEnabled = false
    @State private var notificationTime: Date = {
        // Load saved time from UserDefaults, default to 9:00 AM
        if let savedTime = UserDefaults.standard.object(forKey: "notificationTime") as? Date {
            return savedTime
        }
        var components = DateComponents()
        components.hour = 9
        components.minute = 0
        return Calendar.current.date(from: components) ?? Date()
    }()
    @State private var showingExportSheet = false
    @State private var showingResetAlert = false

    // Highlight Statistics
    private var totalHighlights: Int { highlights.count }
    private var kindleHighlights: Int { highlights.filter { $0.sourceType == .kindle }.count }
    private var webHighlights: Int { highlights.filter { $0.sourceType == .web }.count }
    private var manualHighlights: Int { highlights.filter { $0.sourceType == .manual }.count }
    private var readwiseHighlights: Int { highlights.filter { $0.sourceType == .readwise }.count }

    // Review Statistics
    private var totalReviews: Int { StreakCalculator.totalReviews(from: reviewStats) }
    private var currentStreak: Int { StreakCalculator.currentStreak(from: reviewStats) }
    private var longestStreak: Int { StreakCalculator.longestStreak(from: reviewStats) }
    private var reviewsToday: Int { StreakCalculator.reviewsToday(from: reviewStats) }
    private var avgReviewsPerDay: Double { StreakCalculator.averageReviewsPerDay(from: reviewStats) }

    var body: some View {
        NavigationStack {
            List {
                // Sync section
                syncSection

                // Notifications section
                notificationsSection

                // Statistics section
                statisticsSection

                // Data section
                dataSection

                // About section
                aboutSection
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
            .navigationBarHidden(true)
            .safeAreaInset(edge: .top) {
                HStack {
                    Text("Settings")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(AppTheme.accent)
                    Spacer()
                }
                .padding(.horizontal, AppTheme.paddingMedium)
                .padding(.top, AppTheme.paddingSmall)
                .padding(.bottom, AppTheme.paddingSmall)
                .background(AppTheme.background)
            }
            .sheet(isPresented: $showingExportSheet) {
                ExportView(highlights: highlights)
            }
            .alert("Reset All Data?", isPresented: $showingResetAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Reset", role: .destructive) {
                    resetAllData()
                }
            } message: {
                Text("This will permanently delete all \(totalHighlights) highlights. This action cannot be undone.")
            }
            .onAppear {
                checkNotificationStatus()
            }
        }
    }

    // MARK: - Sections

    private var syncSection: some View {
        Section {
            Button {
                Task {
                    await syncManager.sync(modelContext: modelContext)
                }
            } label: {
                HStack {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundColor(AppTheme.accent)
                    Text("Sync Now")
                        .foregroundColor(.primary)
                    Spacer()
                    if syncManager.isSyncing {
                        ProgressView()
                    }
                }
            }
            .disabled(syncManager.isSyncing)

            Button {
                Task {
                    await syncManager.fullResync(modelContext: modelContext)
                }
            } label: {
                HStack {
                    Image(systemName: "arrow.clockwise")
                        .foregroundColor(.secondary)
                    Text("Full Resync")
                        .foregroundColor(.primary)
                    Spacer()
                }
            }
            .disabled(syncManager.isSyncing)

            if let summary = syncManager.lastSyncSummary {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Last sync summary")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    HStack(spacing: 8) {
                        Text("Push: \(summary.pushed)")
                        Text("Pulled: \(summary.pulledCreated + summary.pulledUpdated + summary.pulledDeleted)")
                        Text("Pages: \(summary.pagesFetched)")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)

                    Text("Rows: \(summary.rowsFetched), took \(summary.elapsedMs)ms")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            if let lastSync = syncManager.lastSyncDate {
                HStack {
                    Text("Last Synced")
                    Spacer()
                    Text(lastSync.formatted(.relative(presentation: .named)))
                        .foregroundColor(.secondary)
                }
            }

            if let error = syncManager.syncError {
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.orange)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        } header: {
            Text("Cloud Sync")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Sync source: Supabase")
                Text("Last hostname used: \(SupabaseService.configuredHost)")
            }
            .foregroundColor(.secondary)
        }
    }

    private var notificationsSection: some View {
        Section {
            Toggle("Daily Review Reminder", isOn: $notificationsEnabled)
                .tint(AppTheme.accent)
                .onChange(of: notificationsEnabled) { _, newValue in
                    if newValue {
                        requestNotificationPermission()
                    } else {
                        NotificationService.shared.cancelAllReminders()
                    }
                }

            if notificationsEnabled {
                DatePicker(
                    "Reminder Time",
                    selection: $notificationTime,
                    displayedComponents: .hourAndMinute
                )
                .onChange(of: notificationTime) { _, newValue in
                    UserDefaults.standard.set(newValue, forKey: "notificationTime")
                    scheduleNotification()
                }
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text("Get a daily reminder to review your highlights")
        }
    }

    private var statisticsSection: some View {
        Group {
            // Highlights section
            Section {
                StatRow(label: "Total", value: "\(totalHighlights)", isBold: true)
                StatRow(label: "Kindle", value: "\(kindleHighlights)")
                StatRow(label: "Readwise", value: "\(readwiseHighlights)")
                StatRow(label: "Web", value: "\(webHighlights)")
                StatRow(label: "Manual", value: "\(manualHighlights)")
            } header: {
                Text("Highlights")
            }

            // Reviews section
            Section {
                StatRow(label: "Total Reviews", value: "\(totalReviews)", isBold: true)
                HStack {
                    Text("Current Streak")
                    Spacer()
                    Text("🔥 \(currentStreak)")
                        .fontWeight(.medium)
                }
                StatRow(label: "Longest Streak", value: "\(longestStreak) days")
                StatRow(label: "Today", value: "\(reviewsToday)")
                StatRow(label: "Daily Average", value: String(format: "%.1f", avgReviewsPerDay))
            } header: {
                Text("Reviews")
            }
        }
    }

    private var dataSection: some View {
        Section("Data") {
            Button {
                showingExportSheet = true
            } label: {
                HStack {
                    Image(systemName: "square.and.arrow.up")
                        .foregroundColor(AppTheme.accent)
                    Text("Export Highlights")
                        .foregroundColor(.primary)
                }
            }

            Button(role: .destructive) {
                showingResetAlert = true
            } label: {
                HStack {
                    Image(systemName: "trash")
                    Text("Reset All Data")
                }
            }
        }
    }

    private var aboutSection: some View {
        Section("About") {
            HStack {
                Text("Version")
                Spacer()
                Text("1.0.0")
                    .foregroundColor(.secondary)
            }

            HStack {
                Text("Cloud Sync")
                Spacer()
                Text("Supabase")
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Actions

    private func checkNotificationStatus() {
        Task {
            await NotificationService.shared.checkAuthorization()
            await MainActor.run {
                notificationsEnabled = NotificationService.shared.isAuthorized
            }
        }
    }

    private func requestNotificationPermission() {
        Task {
            let granted = await NotificationService.shared.requestAuthorization()
            if granted {
                scheduleNotification()
            } else {
                await MainActor.run {
                    notificationsEnabled = false
                }
            }
        }
    }

    private func scheduleNotification() {
        let components = Calendar.current.dateComponents([.hour, .minute], from: notificationTime)
        Task {
            await NotificationService.shared.scheduleDailyReminder(
                hour: components.hour ?? 9,
                minute: components.minute ?? 0
            )
        }
    }

    private func resetAllData() {
        for highlight in highlights {
            modelContext.delete(highlight)
        }
    }
}

// MARK: - Supporting Views

struct StatRow: View {
    let label: String
    let value: String
    var isBold: Bool = false

    var body: some View {
        HStack {
            Text(label)
                .fontWeight(isBold ? .semibold : .regular)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
                .fontWeight(.medium)
        }
    }
}

// MARK: - Export View

struct ExportView: View {
    @Environment(\.dismiss) private var dismiss
    let highlights: [Highlight]

    @State private var exportFormat: ExportFormat = .json
    @State private var cachedExport = ""

    enum ExportFormat: String, CaseIterable {
        case json = "JSON"
        case csv = "CSV"
        case markdown = "Markdown"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // Format picker
                VStack(alignment: .leading, spacing: 8) {
                    Text("FORMAT")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.secondary)

                    Picker("Format", selection: $exportFormat) {
                        ForEach(ExportFormat.allCases, id: \.self) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                // Preview
                VStack(alignment: .leading, spacing: 8) {
                        Text("PREVIEW")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(.secondary)

                    ScrollView {
                        Text(exportPreviewText)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 200)
                    .padding()
                    .background(Color(.systemGray6))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Spacer()

                // Share button
                ShareLink(item: cachedExport) {
                    Text("Share Export")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(AppTheme.accent)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding()
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                refreshExport()
            }
            .onChange(of: exportFormat) {
                refreshExport()
            }
            .onChange(of: highlightsSignature) {
                refreshExport()
            }
        }
    }

    private var highlightsSignature: [String] {
        highlights.map {
            [
                $0.id.uuidString,
                $0.content,
                $0.title ?? "",
                $0.author ?? "",
                $0.sourceTypeRaw,
                $0.tags.joined(separator: ","),
                String($0.reviewCount),
                $0.nextReviewAt?.timeIntervalSince1970.description ?? "nil"
            ].joined(separator: "|")
        }
    }

    private func generateExport() -> String {
        switch exportFormat {
        case .json:
            return generateJSON()
        case .csv:
            return generateCSV()
        case .markdown:
            return generateMarkdown()
        }
    }

    private var exportPreviewText: String {
        let preview = String(cachedExport.prefix(1000))
        if cachedExport.count > 1000 {
            return preview + "\n..."
        }
        return preview
    }

    private func refreshExport() {
        cachedExport = generateExport()
    }

    private func generateJSON() -> String {
        let data = highlights.map { highlight in
            [
                "content": highlight.content,
                "title": highlight.title ?? "",
                "author": highlight.author ?? "",
                "source": highlight.sourceType.rawValue,
                "createdAt": ISO8601DateFormatter().string(from: highlight.createdAt),
                "tags": highlight.tags.joined(separator: ", ")
            ]
        }

        if let jsonData = try? JSONSerialization.data(withJSONObject: data, options: .prettyPrinted),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            return jsonString
        }
        return "[]"
    }

    private func generateCSV() -> String {
        var csv = "Content,Title,Author,Source,Created,Tags\n"
        for highlight in highlights {
            let content = highlight.content.replacingOccurrences(of: "\"", with: "\"\"")
            let title = (highlight.title ?? "").replacingOccurrences(of: "\"", with: "\"\"")
            let author = (highlight.author ?? "").replacingOccurrences(of: "\"", with: "\"\"")
            let date = ISO8601DateFormatter().string(from: highlight.createdAt)
            let tags = highlight.tags.joined(separator: "; ")

            csv += "\"\(content)\",\"\(title)\",\"\(author)\",\"\(highlight.sourceType.rawValue)\",\"\(date)\",\"\(tags)\"\n"
        }
        return csv
    }

    private func generateMarkdown() -> String {
        var md = "# Highlights Export\n\n"
        md += "Exported: \(Date().formatted())\n"
        md += "Total: \(highlights.count) highlights\n\n"
        md += "---\n\n"

        for highlight in highlights {
            md += "> \(highlight.content)\n\n"
            if let author = highlight.author, !author.isEmpty {
                md += "— \(author)"
                if let title = highlight.title, !title.isEmpty {
                    md += ", *\(title)*"
                }
                md += "\n"
            } else if let title = highlight.title, !title.isEmpty {
                md += "— *\(title)*\n"
            }
            md += "\n---\n\n"
        }

        return md
    }
}

#Preview {
    SettingsView()
        .modelContainer(for: [Highlight.self, ReviewStats.self], inMemory: true)
}
