import SwiftUI

// MARK: - Color Extensions

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    /// Creates adaptive color that changes based on color scheme
    static func adaptive(light: String, dark: String) -> Color {
        Color(UIColor { traitCollection in
            traitCollection.userInterfaceStyle == .dark
                ? UIColor(Color(hex: dark))
                : UIColor(Color(hex: light))
        })
    }
}

// MARK: - App Theme

struct AppTheme {
    // Backgrounds - adaptive to system color scheme
    static let background = Color.adaptive(light: "#FAF9F7", dark: "#1C1C1E")
    static let cardBackground = Color.adaptive(light: "#FFFFFF", dark: "#2C2C2E")
    static let surface = Color.adaptive(light: "#F5F3EF", dark: "#1C1C1E")

    // Text - adaptive
    static let textPrimary = Color.adaptive(light: "#1A1A1A", dark: "#FFFFFF")
    static let textSecondary = Color.adaptive(light: "#6B6B6B", dark: "#ABABAB")
    static let textTertiary = Color.adaptive(light: "#9B9B9B", dark: "#8E8E93")

    // Accent (Anthropic-inspired terracotta/coral) - same in both modes
    static let accent = Color(hex: "#D4714E")
    static let accentLight = Color.adaptive(light: "#F5E6E0", dark: "#3D2A24")

    // Review ratings - same in both modes
    static let ratingEasy = Color(hex: "#4A7C59")
    static let ratingGood = Color(hex: "#5B8A6B")
    static let ratingHard = Color(hex: "#C4A35A")
    static let ratingForgot = Color(hex: "#B85C5C")

    // Borders and dividers - adaptive
    static let divider = Color.adaptive(light: "#E5E5E5", dark: "#38383A")
    static let border = Color.adaptive(light: "#D9D9D9", dark: "#48484A")

    // Card styling
    static let cardCornerRadius: CGFloat = 16
    static let cardShadowRadius: CGFloat = 8
    static let cardShadowOpacity: CGFloat = 0.08

    // Spacing
    static let paddingSmall: CGFloat = 8
    static let paddingMedium: CGFloat = 16
    static let paddingLarge: CGFloat = 24
    static let paddingXLarge: CGFloat = 32
    static let spacingTiny: CGFloat = 6
    static let spacingRegular: CGFloat = 12

    // Component tokens
    static let reviewCardMinHeight: CGFloat = 280
    static let reviewCardPadding: CGFloat = 20
}

// MARK: - Typography

struct AppTypography {
    // Titles - Serif for literary feel
    static let titleLarge = Font.system(.largeTitle, design: .serif).weight(.medium)
    static let titleMedium = Font.system(.title2, design: .serif).weight(.medium)
    static let titleSmall = Font.system(.title3, design: .serif).weight(.medium)

    // Body - Clean sans-serif
    static let body = Font.system(.body, design: .default)
    static let bodyMedium = Font.system(.body, design: .default).weight(.medium)

    // Quote - For highlighting text (larger, serif)
    static let quote = Font.system(.title3, design: .serif)
    static let quoteSmall = Font.system(.body, design: .serif)

    // Captions and metadata
    static let caption = Font.system(.caption, design: .default)
    static let captionMedium = Font.system(.caption, design: .default).weight(.medium)

    // Labels
    static let label = Font.system(.subheadline, design: .default)
    static let labelMedium = Font.system(.subheadline, design: .default).weight(.medium)
}

// MARK: - View Modifiers

struct CardStyle: ViewModifier {
    @Environment(\.colorScheme) var colorScheme

    func body(content: Content) -> some View {
        content
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cardCornerRadius))
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.3 : AppTheme.cardShadowOpacity),
                radius: AppTheme.cardShadowRadius,
                x: 0,
                y: 2
            )
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.labelMedium)
            .foregroundColor(.white)
            .padding(.horizontal, AppTheme.paddingLarge)
            .padding(.vertical, AppTheme.paddingMedium)
            .background(AppTheme.accent)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.labelMedium)
            .foregroundColor(AppTheme.accent)
            .padding(.horizontal, AppTheme.paddingLarge)
            .padding(.vertical, AppTheme.paddingMedium)
            .background(AppTheme.accentLight)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.8 : 1.0)
    }
}

// MARK: - View Extensions

extension View {
    func cardStyle() -> some View {
        modifier(CardStyle())
    }

    func primaryButton() -> some View {
        buttonStyle(PrimaryButtonStyle())
    }

    func secondaryButton() -> some View {
        buttonStyle(SecondaryButtonStyle())
    }
}
