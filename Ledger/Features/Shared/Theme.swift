import SwiftUI

/// The look of the app: cream (or charcoal) background, flat cards and a peach accent.
enum Theme {
    static let background = Color(light: 0xF4F1EA, dark: 0x151514)
    static let surface = Color(light: 0xFFFFFF, dark: 0x20201E)
    static let surfaceRaised = Color(light: 0xEBE7DD, dark: 0x2E2E2B)
    static let stroke = Color(light: 0xE2DDD1, dark: 0x343431)

    /// `accent` is for text and icons; `accentFill`, for shapes with `onAccent` on top.
    static let accent = Color(light: 0xA9490F, dark: 0xFFA36C)
    static let accentFill = Color(light: 0xFFA36C, dark: 0xFFA36C)
    static let onAccent = Color(light: 0x242423, dark: 0x1C1512)

    /// The main button: charcoal in light mode, peach in dark mode.
    static let primaryFill = Color(light: 0x242423, dark: 0xFFA36C)
    static let onPrimary = Color(light: 0xFFFFFF, dark: 0x1C1512)

    static let textSecondary = Color(light: 0x66635C, dark: 0xA9A7A1)
    static let textTertiary = Color(light: 0x827E75, dark: 0x85837D)

    static let positive = Color(light: 0x0B7A5C, dark: 0x3DDC97)
    static let negative = Color(light: 0xB4233C, dark: 0xFF7D8A)

    /// Balances and amounts, with fixed-width digits.
    static func amount(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, weight: weight).monospacedDigit()
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    init(light: UInt32, dark: UInt32) {
        let light = UIColor(Color(hex: light)), dark = UIColor(Color(hex: dark))
        // UIKit may resolve it off the main thread.
        self.init(uiColor: UIColor { @Sendable traits in traits.userInterfaceStyle == .dark ? dark : light })
    }
}

extension View {
    /// The themed background, also under a List or Form.
    func themedScreen() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
    }

    /// The background of the rows in a List or Form.
    func themedRows() -> some View {
        listRowBackground(Theme.surface)
            .listRowSeparatorTint(Theme.stroke)
    }

    func card(padding: CGFloat = 16, cornerRadius: CGFloat = 22) -> some View {
        self.padding(padding)
            .background(Theme.surface, in: .rect(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// The main action of a screen, full width.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(isEnabled ? Theme.onPrimary : Theme.textTertiary)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
                isEnabled ? Theme.primaryFill : Theme.surfaceRaised,
                in: .rect(cornerRadius: 12, style: .continuous)
            )
            .modifier(PressScale(isPressed: configuration.isPressed))
    }
}

/// One of the actions of an account: an icon over its name.
struct TileButtonStyle: ButtonStyle {
    var isPrimary = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isPrimary ? Theme.onPrimary : Color.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(
                isPrimary ? Theme.primaryFill : Theme.surfaceRaised,
                in: .rect(cornerRadius: 16, style: .continuous)
            )
            .opacity(isEnabled ? 1 : 0.5)
            .modifier(PressScale(isPressed: configuration.isPressed))
    }
}

/// A small dip while pressed.
private struct PressScale: ViewModifier {
    let isPressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isPressed && reduceMotion ? 0.7 : 1)
            .scaleEffect(isPressed && !reduceMotion ? 0.95 : 1)
            .animation(.snappy(duration: 0.15), value: isPressed)
    }
}

/// The title over a section of a List or Form.
struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .textCase(nil)
    }
}

/// A symbol or a short text on a soft tint of its color.
struct IconBadge<Content: View>: View {
    let color: Color
    @ViewBuilder let content: Content
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 40

    var body: some View {
        content
            .font(.system(size: size * 0.4, weight: .bold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.15), in: .rect(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}
