import SwiftUI
import WordwalkKit

/// Design tokens (SPEC §16): dark first, one warm accent, generous spacing, short transitions.
enum DS {
    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
        static let xxxl: CGFloat = 48
    }

    enum Radius {
        static let s: CGFloat = 6
        static let m: CGFloat = 10
        static let l: CGFloat = 14
        static let xl: CGFloat = 20
    }

    enum Motion {
        /// 150 ms: hover and press feedback.
        static let quick = Animation.easeOut(duration: 0.15)
        /// 200 ms: most state changes and the mascot's mood crossfade.
        static let standard = Animation.easeInOut(duration: 0.2)
        /// 250 ms: screen-level transitions.
        static let gentle = Animation.easeInOut(duration: 0.25)
    }

    enum Palette {
        /// The corgi's warm red-orange. The default accent.
        static let biscuit = Color(red: 0.91, green: 0.55, blue: 0.25)
        static let honey = Color(red: 0.90, green: 0.71, blue: 0.29)
        static let berry = Color(red: 0.84, green: 0.37, blue: 0.48)
        static let mint = Color(red: 0.32, green: 0.74, blue: 0.61)
        /// Cornflower #5A9BE0, the default accent (D-044).
        static let sky = Color(red: 0.353, green: 0.608, blue: 0.878)
        static let lavender = Color(red: 0.61, green: 0.51, blue: 0.88)
        static let success = Color(red: 0.36, green: 0.76, blue: 0.47)
        static let danger = Color(red: 0.92, green: 0.38, blue: 0.36)
    }

    enum Surface {
        static let cardFill = Color.primary.opacity(0.045)
        static let cardStroke = Color.primary.opacity(0.08)
        static let hover = Color.primary.opacity(0.06)
        static let selected = Color.primary.opacity(0.11)
    }

    static func accent(_ choice: AccentChoice) -> Color {
        switch choice {
        case .biscuit: Palette.biscuit
        case .honey: Palette.honey
        case .berry: Palette.berry
        case .mint: Palette.mint
        case .sky: Palette.sky
        case .lavender: Palette.lavender
        }
    }
}

/// A quiet rounded panel used for cards across the app.
struct CardModifier: ViewModifier {
    var padding: CGFloat = DS.Spacing.l

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(DS.Surface.cardFill, in: .rect(cornerRadius: DS.Radius.l))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.l).strokeBorder(DS.Surface.cardStroke))
    }
}

extension View {
    func card(padding: CGFloat = DS.Spacing.l) -> some View {
        modifier(CardModifier(padding: padding))
    }
}

extension AccentChoice {
    /// String Catalog key for the color's name.
    var titleKey: String {
        switch self {
        case .biscuit: "accent.biscuit"
        case .honey: "accent.honey"
        case .berry: "accent.berry"
        case .mint: "accent.mint"
        case .sky: "accent.sky"
        case .lavender: "accent.lavender"
        }
    }
}
