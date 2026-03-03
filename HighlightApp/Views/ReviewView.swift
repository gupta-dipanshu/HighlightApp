import SwiftUI
import SwiftData
import UIKit

struct ReviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<Highlight> { highlight in
            !highlight.isDiscarded
        },
        sort: \Highlight.nextReviewAt
    ) private var allHighlights: [Highlight]

    @Query(sort: \ReviewStats.date, order: .reverse) private var reviewStats: [ReviewStats]

    @State private var currentIndex = 0
    @State private var showingDailyLimitView = false
    @State private var dailyLimit = 10
    @State private var sessionReviews = 0
    @State private var showingCalendar = false

    @State private var currentStreak: Int = 0
    @State private var reviewsDoneToday: Int = 0

    // Gesture tracking for swipe interactions
    @State private var dueHighlights: [Highlight] = []
    @State private var cardOffset: CGSize = .zero
    @State private var cardRotation: Double = 0
    @State private var isHandlingSwipe = false
    @State private var showReviewResult = false
    @State private var lastReviewAction: ReviewAction?
    @State private var expandedHighlightId: UUID?

    private var currentHighlight: Highlight? {
        guard currentIndex < dueHighlights.count else { return nil }
        return dueHighlights[currentIndex]
    }

    var body: some View {
        NavigationStack {
            Group {
                if showingDailyLimitView {
                    dailyLimitView
                } else if dueHighlights.isEmpty {
                    emptyStateView
                } else {
                    reviewContent
                }
            }
            .background(AppTheme.background)
            .navigationTitle("Review")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingCalendar = true } label: {
                        HStack(spacing: 4) {
                            Text("🔥")
                            Text("\(currentStreak)")
                                .fontWeight(.semibold)
                        }
                    }
                }
            }
        }
            .sheet(isPresented: $showingCalendar) {
                StreakCalendarView(reviewStats: reviewStats)
            }
            .task {
                updateCachedValues()
                refreshDueHighlights()
            }
            .onChange(of: allHighlightsMutationSignature) {
                refreshDueHighlights()
            }
            .onChange(of: reviewStats.count) {
                updateStreakValues()
            }
            .onChange(of: currentHighlight?.id) { _ in
                expandedHighlightId = nil
            }
    }

    private var allHighlightsMutationSignature: [String] {
        allHighlights.map { highlight in
            return "\(highlight.id.uuidString)|\(highlight.isFavorite)|\(highlight.isMastered)|\(highlight.isDiscarded)|\(highlight.reviewCount)|\(highlight.interval)|\(highlight.nextReviewAt?.timeIntervalSince1970 ?? -1)"
        }
    }

    private var reviewResultText: String? {
        guard let lastReviewAction else { return nil }
        return "Reviewed: \(lastReviewAction.label)"
    }

    private func updateCachedValues() {
        updateStreakValues()
        refreshDueHighlights()
    }

    private func updateStreakValues() {
        currentStreak = StreakCalculator.currentStreak(from: reviewStats)
        reviewsDoneToday = StreakCalculator.reviewsToday(from: reviewStats)
    }

    // MARK: - Review Content

    private var reviewContent: some View {
        VStack(spacing: 16) {
            // Progress
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Queue")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Text("\(min(currentIndex + 1, dueHighlights.count))/\(dueHighlights.count)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Today")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Text("\(reviewsDoneToday + sessionReviews)/\(dailyLimit)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal)

            if let reviewResultText {
                Text(reviewResultText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                    .transition(.opacity)
                    .opacity(showReviewResult ? 1 : 0)
            }

            Spacer()

            // Card with swipe gestures
            if let highlight = currentHighlight {
                swipeableCard(highlight)
            }

            Spacer()

            // Action buttons
            actionButtons
                .padding(.bottom, 8)
        }
    }

    // MARK: - Swipeable Card

    private func swipeableCard(_ highlight: Highlight) -> some View {
        let thresholds = SwipeThresholds()

        return ZStack {
            reviewCard(highlight)

            // Gesture feedback overlays
            gestureOverlay(
                icon: "checkmark",
                color: .green,
                opacity: cardOffset.width > 0 ? min(cardOffset.width / thresholds.horizontal, 1) : 0
            )

            gestureOverlay(
                icon: "xmark",
                color: .red,
                opacity: cardOffset.width < 0 ? min(-cardOffset.width / thresholds.horizontal, 1) : 0
            )

            gestureOverlay(
                icon: "heart.fill",
                color: .pink,
                opacity: cardOffset.height < 0 && abs(cardOffset.width) < 50
                    ? min(-cardOffset.height / abs(thresholds.vertical), 1) : 0
            )
        }
        .offset(cardOffset)
        .rotationEffect(.degrees(cardRotation))
        .gesture(
            DragGesture(minimumDistance: 12, coordinateSpace: .local)
                .onChanged { gesture in
                    guard !isHandlingSwipe else { return }
                    cardOffset = gesture.translation
                    // Subtle rotation based on horizontal offset, clamped to ±15°
                    cardRotation = min(max(Double(gesture.translation.width / 20), -15), 15)
                }
                .onEnded { gesture in
                    guard !isHandlingSwipe else { return }
                    let action = determineSwipeAction(
                        translation: gesture.translation,
                        predictedTranslation: gesture.predictedEndTranslation,
                        thresholds: thresholds
                    )

                    if let action {
                        flyOffCard(action: action)
                    } else {
                        resetCardTransform(animated: true)
                    }
                }
        )
    }

    private func gestureOverlay(icon: String, color: Color, opacity: Double) -> some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(color.opacity(0.2 * opacity))
            .overlay(
                Image(systemName: icon)
                    .font(.system(size: 60, weight: .bold))
                    .foregroundStyle(color)
                    .opacity(opacity)
            )
            .padding(.horizontal)
            .allowsHitTesting(false)
    }

    private enum SwipeDirection {
        case left, right, up
    }

    private func flyOffCard(action: ReviewAction) {
        guard !isHandlingSwipe else { return }
        isHandlingSwipe = true

        let direction = swipeDirection(for: action)
        let targetOffset: CGSize
        switch direction {
        case .right:
            targetOffset = CGSize(width: 500, height: 0)
        case .left:
            targetOffset = CGSize(width: -500, height: 0)
        case .up:
            targetOffset = CGSize(width: 0, height: -600)
        }

        withAnimation(.easeOut(duration: 0.3)) {
            cardOffset = targetOffset
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            completeReview(action)
        }
    }

    private struct SwipeThresholds {
        let horizontal: CGFloat = 90
        let vertical: CGFloat = -90
        let horizontalDominance: CGFloat = 1.2
        let verticalDominance: CGFloat = 1.4
        let minimumDistance: CGFloat = 24
    }

    private func determineSwipeAction(
        translation: CGSize,
        predictedTranslation: CGSize,
        thresholds: SwipeThresholds
    ) -> ReviewAction? {
        let immediateAction = determineSwipeActionFromTranslation(
            translation,
            thresholds: thresholds
        )
        if let immediateAction {
            return immediateAction
        }

        return determineSwipeActionFromTranslation(
            predictedTranslation,
            thresholds: thresholds,
            usePredicted: true
        )
    }

    private func determineSwipeActionFromTranslation(
        _ translation: CGSize,
        thresholds: SwipeThresholds,
        usePredicted: Bool = false
    ) -> ReviewAction? {
        let horizontalDistance = translation.width
        let verticalDistance = translation.height
        let absHorizontal = abs(horizontalDistance)
        let absVertical = abs(verticalDistance)
        let magnitude = hypot(horizontalDistance, verticalDistance)

        if magnitude < thresholds.minimumDistance {
            return nil
        }

        let requiresHorizontalDominance = absHorizontal > absVertical * thresholds.horizontalDominance
        if absHorizontal > thresholds.horizontal && requiresHorizontalDominance {
            return horizontalDistance > 0 ? .done : .discard
        }

        let requiresVerticalDominance = absVertical > absHorizontal * thresholds.verticalDominance
        if verticalDistance < thresholds.vertical && requiresVerticalDominance {
            return .favorite
        }

        if usePredicted {
            if absHorizontal > absVertical && absHorizontal > thresholds.horizontal {
                return horizontalDistance > 0 ? .done : .discard
            }
            if verticalDistance < thresholds.vertical && absVertical > absHorizontal * thresholds.verticalDominance {
                return .favorite
            }
        }

        return nil
    }

    private func swipeDirection(for action: ReviewAction) -> SwipeDirection {
        switch action {
        case .discard:
            return .left
        case .favorite:
            return .up
        case .done:
            return .right
        case .master:
            return .right
        }
    }

    // MARK: - Card

    private func reviewCard(_ highlight: Highlight) -> some View {
        let titleText = formattedBook(for: highlight)
        let authorText = formattedAuthor(for: highlight)
        let isExpanded = expandedHighlightId == highlight.id
        let previewLineLimit = 7
        let shouldShowReadMore = highlight.content.count > 280

        return VStack(alignment: .leading, spacing: AppTheme.spacingRegular) {
            // Attribution
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText)
                        .font(AppTypography.titleSmall)
                        .fontWeight(.semibold)
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(2)
                    if !authorText.isEmpty {
                        Text(authorText)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Text(highlight.sourceType.rawValue)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppTheme.textTertiary)
                }
                Spacer()
                if highlight.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(.pink)
                }
            }

            // Quote
            Text(highlight.content)
                .font(AppTypography.quote)
                .lineSpacing(6)
                .lineLimit(isExpanded ? nil : previewLineLimit)

            if shouldShowReadMore {
                Button(isExpanded ? "Show less" : "Read more") {
                    expandedHighlightId = isExpanded ? nil : highlight.id
                }
                .font(AppTypography.caption)
                .foregroundStyle(AppTheme.accent)
                .buttonStyle(.plain)
            }
        }
        .padding(AppTheme.reviewCardPadding)
        .frame(maxWidth: .infinity, minHeight: AppTheme.reviewCardMinHeight, alignment: .topLeading)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        .padding(.horizontal)
    }

    // MARK: - Action Buttons

    private var actionButtons: some View {
        HStack(spacing: 24) {
            // Discard
            Button {
                processReview(.discard)
            } label: {
                Image(systemName: "xmark")
                    .font(.title2)
                    .foregroundStyle(.red)
                    .frame(width: 56, height: 56)
                    .background(.red.opacity(0.12))
                    .clipShape(Circle())
            }

            // Favorite
            Button {
                processReview(.favorite)
            } label: {
                Image(systemName: currentHighlight?.isFavorite == true ? "heart.fill" : "heart")
                    .font(.title2)
                    .foregroundStyle(.pink)
                    .frame(width: 56, height: 56)
                    .background(.pink.opacity(0.12))
                    .clipShape(Circle())
            }

            // Done
            Button {
                processReview(.done)
            } label: {
                Image(systemName: "checkmark")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 72, height: 72)
                    .background(AppTheme.accent)
                    .clipShape(Circle())
            }
        }
        .disabled(isHandlingSwipe || currentHighlight == nil)
    }

    // MARK: - Empty State

    private var emptyStateView: some View {
        ContentUnavailableView {
            Label("All caught up!", systemImage: "checkmark.circle")
        } description: {
            Text("No highlights due for review")
        }
    }

    // MARK: - Daily Limit View

    private var dailyLimitView: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 60))
                .foregroundStyle(AppTheme.accent)

            Text("Done for today!")
                .font(.title2.bold())

            Text("\(sessionReviews) highlights reviewed")
                .foregroundStyle(.secondary)

            if currentStreak > 0 {
                Text("🔥 \(currentStreak) day streak!")
                    .font(.headline)
                    .foregroundStyle(AppTheme.accent)
            }

            VStack(spacing: 12) {
                Button("Review More (+10)") {
                    dailyLimit += 10
                    showingDailyLimitView = false
                }
                .buttonStyle(.borderedProminent)

                Button("Done") {
                    currentIndex = 0
                    sessionReviews = 0
                    showingDailyLimitView = false
                }
                .foregroundStyle(.secondary)
            }
            .padding(.top)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Actions

    private func processReview(_ action: ReviewAction) {
        guard !isHandlingSwipe else { return }
        isHandlingSwipe = true
        completeReview(action)
    }

    private func completeReview(_ action: ReviewAction) {
        guard let highlight = currentHighlight else {
            isHandlingSwipe = false
            return
        }

        let reviewedId = highlight.id

        SpacedRepetition.processReview(highlight, action: action)
        triggerReviewFeedback(for: action)
        recordReview()
        sessionReviews += 1
        showResult(for: action)
        removeReviewedHighlight(reviewedId)

        advanceAfterReview()
        resetCardTransform(animated: false)
        isHandlingSwipe = false

        DispatchQueue.main.async {
            refreshDueHighlights()
        }
    }

    private func refreshDueHighlights() {
        dueHighlights = allHighlights.filter { $0.isDueForReview }
        updateCurrentIndexIfNeeded()
    }

    private func removeReviewedHighlight(_ reviewedId: UUID) {
        if let index = dueHighlights.firstIndex(where: { $0.id == reviewedId }) {
            dueHighlights.remove(at: index)
            if currentIndex > index {
                currentIndex -= 1
            }
        }
        updateCurrentIndexIfNeeded()
    }

    private func recordReview() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        if let todayStats = reviewStats.first(where: { calendar.isDate($0.date, inSameDayAs: today) }) {
            todayStats.incrementReviewCount()
            reviewsDoneToday += 1
        } else {
            let newStats = ReviewStats(date: today)
            newStats.incrementReviewCount()
            modelContext.insert(newStats)
            reviewsDoneToday = 1
        }
    }

    private func advanceAfterReview() {
        if reviewsDoneToday + sessionReviews >= dailyLimit {
            showingDailyLimitView = true
            return
        }

        updateCurrentIndexIfNeeded()
    }

    private func updateCurrentIndexIfNeeded() {
        if dueHighlights.isEmpty {
            currentIndex = 0
            return
        }

        if currentIndex >= dueHighlights.count {
            currentIndex = dueHighlights.count - 1
        }
    }

    private func resetCardTransform(animated: Bool) {
        let reset = {
            cardOffset = .zero
            cardRotation = 0
        }

        if animated {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                reset()
            }
        } else {
            reset()
        }
    }

    private func formattedBook(for highlight: Highlight) -> String {
        if let title = highlight.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return title.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return "Untitled"
    }

    private func formattedAuthor(for highlight: Highlight) -> String {
        if let author = highlight.author, !author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "by \(author.trimmingCharacters(in: .whitespacesAndNewlines))"
        }
        return ""
    }

    private func showResult(for action: ReviewAction) {
        lastReviewAction = action
        withAnimation(.easeInOut(duration: 0.2)) {
            showReviewResult = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard lastReviewAction == action else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                showReviewResult = false
                lastReviewAction = nil
            }
        }
    }

    private func triggerReviewFeedback(for action: ReviewAction) {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()

        switch action {
        case .done, .favorite:
            generator.notificationOccurred(.success)
        case .discard:
            generator.notificationOccurred(.error)
        case .master:
            generator.notificationOccurred(.warning)
        }
    }
}

// MARK: - Streak Calendar View

struct StreakCalendarView: View {
    @Environment(\.dismiss) private var dismiss
    let reviewStats: [ReviewStats]

    private let columns = Array(repeating: GridItem(.flexible()), count: 7)
    private let calendar = Calendar.current

    private var reviewDates: Set<Date> {
        StreakCalculator.reviewDates(from: reviewStats, lastDays: 60)
    }

    var body: some View {
        NavigationStack {
            List {
                // Stats
                Section {
                    HStack {
                        statItem("Current Streak", StreakCalculator.currentStreak(from: reviewStats), "🔥")
                        Divider()
                        statItem("Longest Streak", StreakCalculator.longestStreak(from: reviewStats), "🏆")
                    }
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                }

                // Calendar
                Section("Last 60 Days") {
                    VStack(spacing: 8) {
                        HStack {
                            ForEach(["S", "M", "T", "W", "T", "F", "S"], id: \.self) { day in
                                Text(day)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .frame(maxWidth: .infinity)
                            }
                        }

                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(calendarDays(), id: \.self) { date in
                                if let date = date {
                                    calendarDay(date)
                                } else {
                                    Color.clear.aspectRatio(1, contentMode: .fit)
                                }
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                }
            }
            .navigationTitle("Streak")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func statItem(_ title: String, _ value: Int, _ emoji: String) -> some View {
        VStack(spacing: 4) {
            Text(emoji).font(.title2)
            Text("\(value)")
                .font(.system(size: 24, weight: .bold))
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func calendarDays() -> [Date?] {
        var days: [Date?] = []
        let today = calendar.startOfDay(for: Date())
        guard let startDate = calendar.date(byAdding: .day, value: -59, to: today) else { return days }

        let weekday = calendar.component(.weekday, from: startDate)
        for _ in 1..<weekday { days.append(nil) }

        var current = startDate
        while current <= today {
            days.append(current)
            current = calendar.date(byAdding: .day, value: 1, to: current)!
        }
        return days
    }

    private func calendarDay(_ date: Date) -> some View {
        let hasReview = reviewDates.contains(calendar.startOfDay(for: date))
        let isToday = calendar.isDateInToday(date)

        return Circle()
            .fill(hasReview ? Color.green : Color.gray.opacity(0.2))
            .aspectRatio(1, contentMode: .fit)
            .overlay(
                Circle()
                    .stroke(isToday ? AppTheme.accent : Color.clear, lineWidth: 2)
            )
    }
}

#Preview {
    ReviewView()
        .modelContainer(for: [Highlight.self, ReviewStats.self], inMemory: true)
}
