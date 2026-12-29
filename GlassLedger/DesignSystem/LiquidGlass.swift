import SwiftUI

public extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b, a: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b, a) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF, 255)
        case 8:
            (r, g, b, a) = ((int >> 24) & 0xFF, (int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b, a) = (94, 158, 255, 255)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

/// Luminous ambient backdrop that gives Liquid Glass surfaces rich refraction and depth.
public struct AmbientMeshBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                .init(0.0, 0.0), .init(0.5, 0.0), .init(1.0, 0.0),
                .init(0.0, 0.5), .init(0.55, 0.45), .init(1.0, 0.5),
                .init(0.0, 1.0), .init(0.5, 1.0), .init(1.0, 1.0)
            ],
            colors: colorScheme == .dark ? darkColors : lightColors
        )
        .ignoresSafeArea()
    }

    private var lightColors: [Color] {
        [
            Color(hex: "#DCEBFF"), Color(hex: "#EEF4FF"), Color(hex: "#E6E4FF"),
            Color(hex: "#E8F6FF"), Color(hex: "#F6F8FC"), Color(hex: "#F1E8FF"),
            Color(hex: "#E6F4F1"), Color(hex: "#EDF3FA"), Color(hex: "#E7EEFF")
        ]
    }

    private var darkColors: [Color] {
        [
            Color(hex: "#0A1328"), Color(hex: "#101B36"), Color(hex: "#191538"),
            Color(hex: "#0A1B2C"), Color(hex: "#0E1629"), Color(hex: "#1C1433"),
            Color(hex: "#07121E"), Color(hex: "#0B1424"), Color(hex: "#131229")
        ]
    }
}

/// Core Liquid Glass modifier: uses native Apple iOS 26 `.glassEffect(...)` when compiled on Xcode 26+
/// and running on iOS 26+, and gracefully renders a specular multi-layer liquid glass surface on iOS 18+.
public struct LiquidGlassModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    public var cornerRadius: CGFloat
    public var tint: Color?
    public var interactive: Bool

    public init(cornerRadius: CGFloat = 24, tint: Color? = nil, interactive: Bool = false) {
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.interactive = interactive
    }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(
                    {
                        var style = Glass.regular
                        if let tint {
                            style = style.tint(tint.opacity(0.22))
                        }
                        if interactive {
                            style = style.interactive()
                        }
                        return style
                    }(),
                    in: shape
                )
        } else {
            fallbackGlass(content: content, shape: shape)
        }
        #else
        fallbackGlass(content: content, shape: shape)
        #endif
    }

    @ViewBuilder
    private func fallbackGlass(content: Content, shape: RoundedRectangle) -> some View {
        let isDark = colorScheme == .dark
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)

                    if let tint {
                        shape.fill(tint.opacity(isDark ? 0.16 : 0.11))
                    }

                    // Specular liquid sheen from top-left to bottom-right
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isDark ? 0.16 : 0.55),
                                Color.white.opacity(isDark ? 0.03 : 0.12),
                                Color.clear,
                                Color.white.opacity(isDark ? 0.05 : 0.18)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            }
            .overlay {
                // Rim-light refractive edge
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isDark ? 0.42 : 0.85),
                            Color.white.opacity(isDark ? 0.10 : 0.25),
                            Color.white.opacity(isDark ? 0.04 : 0.12),
                            Color.white.opacity(isDark ? 0.22 : 0.55)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
            }
            .clipShape(shape)
            .shadow(
                color: Color.black.opacity(isDark ? 0.34 : 0.08),
                radius: isDark ? 18 : 14,
                x: 0,
                y: isDark ? 10 : 8
            )
    }
}

public extension View {
    func liquidGlass(
        cornerRadius: CGFloat = 24,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(LiquidGlassModifier(cornerRadius: cornerRadius, tint: tint, interactive: interactive))
    }
}

public struct LiquidGlassCard<Content: View>: View {
    private let cornerRadius: CGFloat
    private let tint: Color?
    private let padding: CGFloat
    private let content: () -> Content

    public init(
        cornerRadius: CGFloat = 24,
        tint: Color? = nil,
        padding: CGFloat = 16,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.padding = padding
        self.content = content
    }

    public var body: some View {
        content()
            .padding(padding)
            .liquidGlass(cornerRadius: cornerRadius, tint: tint)
    }
}

public struct LiquidGlassPillButtonStyle: ButtonStyle {
    public var tint: Color?

    public init(tint: Color? = nil) {
        self.tint = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .liquidGlass(cornerRadius: 999, tint: tint, interactive: true)
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}
