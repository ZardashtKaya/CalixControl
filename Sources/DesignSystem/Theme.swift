import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Design System Tokens

/// Centralized visual language for CalixControl: adaptive semantic colors,
/// atmospheric gradients, Dynamic Type tokens, spacing rhythm, and card geometry.
enum CalixTheme {

    // MARK: Semantic Colors

    enum Colors {
        /// Primary interactive accent (deep sapphire in Light, electric cyan in Dark).
        static let accent = adaptiveColor(
            named: "AccentColor",
            light: (0.039, 0.400, 0.839),
            dark: (0.133, 0.765, 0.941)
        )

        /// 5 GHz Wi-Fi band accent (crisp cyan-blue).
        static let band5GHz = adaptiveColor(
            named: "Band5GHz",
            light: (0.000, 0.518, 0.780),
            dark: (0.220, 0.831, 1.000)
        )

        /// 2.4 GHz Wi-Fi band accent (warm amber-orange).
        static let band24GHz = adaptiveColor(
            named: "Band24GHz",
            light: (0.851, 0.467, 0.024),
            dark: (1.000, 0.663, 0.220)
        )

        /// Wired Ethernet / LAN link accent (clean indigo).
        static let bandEthernet = adaptiveColor(
            named: "BandEthernet",
            light: (0.310, 0.275, 0.898),
            dark: (0.506, 0.549, 0.973)
        )

        /// Guest network / secondary isolated SSID accent (vibrant teal).
        static let bandGuest = adaptiveColor(
            named: nil,
            light: (0.051, 0.580, 0.533),
            dark: (0.176, 0.831, 0.749)
        )

        /// Optimal / Online / Connected state (emerald green).
        static let healthy = adaptiveColor(
            named: "StatusHealthy",
            light: (0.020, 0.588, 0.412),
            dark: (0.204, 0.827, 0.600)
        )

        /// Degraded / Fair / Attention needed state (warm amber).
        static let warning = adaptiveColor(
            named: "StatusWarning",
            light: (0.851, 0.467, 0.024),
            dark: (0.984, 0.749, 0.141)
        )

        /// Offline / Weak / Critical failure state (crimson red).
        static let critical = adaptiveColor(
            named: "StatusCritical",
            light: (0.863, 0.149, 0.149),
            dark: (0.973, 0.443, 0.443)
        )

        /// Screen backdrop behind grouped router cards.
        static let canvas = adaptiveColor(
            named: "SurfaceCanvas",
            light: (0.949, 0.961, 0.980),
            dark: (0.035, 0.051, 0.086)
        )

        /// Primary card container surface.
        static let cardSurface = adaptiveColor(
            named: "SurfaceCard",
            light: (1.000, 1.000, 1.000),
            dark: (0.075, 0.102, 0.161)
        )

        /// Secondary nested tile or elevated pill surface inside cards.
        static let cardSurfaceElevated = adaptiveColor(
            named: "SurfaceCardElevated",
            light: (0.957, 0.969, 0.988),
            dark: (0.106, 0.141, 0.220)
        )

        /// Hairline structural border around cards and controls.
        static let cardBorder = adaptiveColor(
            named: "CardBorder",
            light: (0.851, 0.886, 0.941),
            dark: (0.149, 0.200, 0.302)
        )

        static let textPrimary = Color.primary
        static let textSecondary = Color.secondary

        #if canImport(UIKit)
        static let textTertiary = Color(uiColor: .tertiaryLabel)
        #else
        static let textTertiary = Color.secondary.opacity(0.65)
        #endif

        /// Resolves a named color from `Assets.xcassets` when bundled, falling back
        /// cleanly to an adaptive light/dark dynamic color so previews and early builds never lose styling.
        private static func adaptiveColor(
            named assetName: String?,
            light: (CGFloat, CGFloat, CGFloat),
            dark: (CGFloat, CGFloat, CGFloat)
        ) -> Color {
            #if canImport(UIKit)
            if let assetName, let bundled = UIColor(named: assetName, in: .main, compatibleWith: nil) {
                return Color(uiColor: bundled)
            }
            let dynamic = UIColor { traits in
                if traits.userInterfaceStyle == .dark {
                    return UIColor(red: dark.0, green: dark.1, blue: dark.2, alpha: 1.0)
                }
                return UIColor(red: light.0, green: light.1, blue: light.2, alpha: 1.0)
            }
            return Color(uiColor: dynamic)
            #else
            return Color(red: light.0, green: light.1, blue: light.2)
            #endif
        }
    }

    // MARK: Gradients

    enum Gradients {
        /// Brand fiber-optic accent gradient (sapphire -> electric cyan).
        static let fiberAccent = LinearGradient(
            colors: [
                Color(red: 0.04, green: 0.42, blue: 0.88),
                Color(red: 0.14, green: 0.78, blue: 0.95)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        /// 5 GHz band gradient.
        static let band5GHz = LinearGradient(
            colors: [Colors.band5GHz, Colors.accent],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        /// 2.4 GHz band gradient.
        static let band24GHz = LinearGradient(
            colors: [Colors.band24GHz, Color(red: 0.96, green: 0.38, blue: 0.14)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        /// Wired Ethernet gradient.
        static let ethernet = LinearGradient(
            colors: [Colors.bandEthernet, Color(red: 0.44, green: 0.32, blue: 0.96)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        /// Translucent vertical area fill for live latency sparklines.
        static func telemetryArea(tint: Color = Colors.band5GHz) -> LinearGradient {
            LinearGradient(
                colors: [tint.opacity(0.32), tint.opacity(0.08), tint.opacity(0.0)],
                startPoint: .top,
                endPoint: .bottom
            )
        }

        /// Subtle top-to-bottom depth gradient for card containers.
        static func cardSurface(for scheme: ColorScheme) -> LinearGradient {
            if scheme == .dark {
                return LinearGradient(
                    colors: [
                        Color(red: 0.095, green: 0.130, blue: 0.205),
                        Color(red: 0.068, green: 0.094, blue: 0.150)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            return LinearGradient(
                colors: [
                    Color.white,
                    Color(red: 0.976, green: 0.984, blue: 0.996)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }

        /// Specular hairline border stroke giving Apple-native glass card crispness.
        static func cardBorder(for scheme: ColorScheme, tint: Color? = nil) -> LinearGradient {
            if let tint {
                return LinearGradient(
                    colors: [tint.opacity(scheme == .dark ? 0.55 : 0.40), tint.opacity(0.12)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            if scheme == .dark {
                return LinearGradient(
                    colors: [Color.white.opacity(0.15), Color.white.opacity(0.04)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            return LinearGradient(
                colors: [Color.black.opacity(0.06), Color.black.opacity(0.09)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }

        /// Atmospheric radial backdrop for `HealthGaugeCard`.
        static func heroSurface(status: HealthStatus, scheme: ColorScheme) -> LinearGradient {
            let tint = status.color
            if scheme == .dark {
                return LinearGradient(
                    colors: [
                        tint.opacity(0.18),
                        Color(red: 0.075, green: 0.106, blue: 0.175),
                        Color(red: 0.055, green: 0.078, blue: 0.132)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            return LinearGradient(
                colors: [
                    tint.opacity(0.10),
                    Color.white,
                    Color(red: 0.968, green: 0.980, blue: 0.998)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    // MARK: Typography

    enum Typography {
        static let heroValue: Font = .system(.largeTitle, design: .rounded, weight: .bold)
        static let metricValue: Font = .system(.title2, design: .rounded, weight: .bold)
        static let metricCompact: Font = .system(.title3, design: .rounded, weight: .semibold)
        static let sectionTitle: Font = .system(.headline, design: .default, weight: .semibold)
        static let cardTitle: Font = .system(.subheadline, design: .default, weight: .semibold)
        static let cardSubtitle: Font = .system(.footnote, design: .default, weight: .regular)
        static let body: Font = .system(.subheadline, design: .default, weight: .regular)
        static let caption: Font = .system(.caption, design: .default, weight: .medium)
        static let badge: Font = .system(.caption2, design: .rounded, weight: .bold)
        static let mono: Font = .system(.footnote, design: .monospaced, weight: .medium)
        static let monoCaption: Font = .system(.caption, design: .monospaced, weight: .regular)
    }

    // MARK: Spacing & Radii

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 6
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
    }

    enum Radius {
        static let sm: CGFloat = 10
        static let md: CGFloat = 14
        static let lg: CGFloat = 18
        static let xl: CGFloat = 22
        static let pill: CGFloat = 999
    }
}

// MARK: - Semantic Domain Enums

/// Unified health state for WAN, IPv4, Wi-Fi radios, and gateway telemetry.
enum HealthStatus: String, Sendable, Hashable, CaseIterable {
    case healthy
    case degraded
    case offline
    case unknown

    /// Parses Calix gateway link color strings (`"green"`, `"yellow"`, `"amber"`, `"red"`).
    init(routerColor: String?) {
        switch routerColor?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "green", "up", "connected", "ok":
            self = .healthy
        case "yellow", "orange", "amber", "degraded", "warning":
            self = .degraded
        case "red", "down", "disconnected", "error", "offline":
            self = .offline
        default:
            self = .unknown
        }
    }

    var color: Color {
        switch self {
        case .healthy: return CalixTheme.Colors.healthy
        case .degraded: return CalixTheme.Colors.warning
        case .offline: return CalixTheme.Colors.critical
        case .unknown: return .secondary
        }
    }

    var label: String {
        switch self {
        case .healthy: return "Healthy"
        case .degraded: return "Degraded"
        case .offline: return "Offline"
        case .unknown: return "Checking"
        }
    }

    var systemImage: String {
        switch self {
        case .healthy: return "checkmark.shield.fill"
        case .degraded: return "exclamationmark.triangle.fill"
        case .offline: return "wifi.slash"
        case .unknown: return "ellipsis.circle.fill"
        }
    }
}

/// Color-coded RSSI quality tiers shared between `SignalStrengthBadge` and `SignalHistogramChart`.
enum SignalQuality: String, Sendable, Hashable, CaseIterable, Identifiable {
    case excellent
    case good
    case fair
    case weak

    var id: String { rawValue }

    /// Classifies an RSSI measurement in dBm into standard Wi-Fi signal quality tiers.
    init(rssi: Int) {
        switch rssi {
        case (-55)...:
            self = .excellent
        case (-67)..<(-55):
            self = .good
        case (-77)..<(-67):
            self = .fair
        default:
            self = .weak
        }
    }

    var label: String {
        switch self {
        case .excellent: return "Excellent"
        case .good: return "Good"
        case .fair: return "Fair"
        case .weak: return "Weak"
        }
    }

    var shortRange: String {
        switch self {
        case .excellent: return "≥ -55 dBm"
        case .good: return "-56 to -67"
        case .fair: return "-68 to -77"
        case .weak: return "< -77 dBm"
        }
    }

    var bars: Int {
        switch self {
        case .excellent: return 4
        case .good: return 3
        case .fair: return 2
        case .weak: return 1
        }
    }

    var color: Color {
        switch self {
        case .excellent: return CalixTheme.Colors.healthy
        case .good: return CalixTheme.Colors.band5GHz
        case .fair: return CalixTheme.Colors.warning
        case .weak: return CalixTheme.Colors.critical
        }
    }
}

/// Network radio band or physical interface classification used by `BandPill` and telemetry charts.
enum NetworkBandKind: Sendable, Hashable {
    case ghz5
    case ghz24
    case ethernet
    case guest
    case custom(String)

    /// Parses raw Calix frequency or interface strings (e.g. `"5GHz"`, `"2dot4g"`, `"Ethernet"`).
    init(rawLabel: String) {
        let normalized = rawLabel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.contains("guest") {
            self = .guest
        } else if normalized.contains("5g") || normalized.contains("5 ghz") || normalized == "5" {
            self = .ghz5
        } else if normalized.contains("2.4") || normalized.contains("2dot4") || normalized.contains("24g") {
            self = .ghz24
        } else if normalized.contains("eth") || normalized.contains("lan") || normalized.contains("wired") {
            self = .ethernet
        } else {
            self = .custom(rawLabel.isEmpty ? "Network" : rawLabel)
        }
    }

    var title: String {
        switch self {
        case .ghz5: return "5 GHz"
        case .ghz24: return "2.4 GHz"
        case .ethernet: return "Ethernet"
        case .guest: return "Guest"
        case .custom(let label): return label
        }
    }

    var systemImage: String {
        switch self {
        case .ghz5, .ghz24: return "wifi"
        case .ethernet: return "cable.connector"
        case .guest: return "person.2.wave.2"
        case .custom: return "network"
        }
    }

    var color: Color {
        switch self {
        case .ghz5: return CalixTheme.Colors.band5GHz
        case .ghz24: return CalixTheme.Colors.band24GHz
        case .ethernet: return CalixTheme.Colors.bandEthernet
        case .guest: return CalixTheme.Colors.bandGuest
        case .custom: return CalixTheme.Colors.accent
        }
    }
}

// MARK: - Card Container Modifiers

/// Visual surface variants for `routerCard(...)`.
enum RouterCardStyle: Sendable {
    /// Primary elevated surface with hairline specular border.
    case standard
    /// Secondary nested surface for sub-panels inside a card.
    case elevated
    /// Subtle translucent accent wash with tinted border.
    case tinted(Color)
    /// Ultra-thin frosted glass card for floating HUDs and hero overlays.
    case glass
}

struct RouterCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    let padding: CGFloat
    let cornerRadius: CGFloat
    let style: RouterCardStyle

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(backgroundShape)
            .overlay(borderShape)
            .shadow(
                color: shadowColor,
                radius: colorScheme == .dark ? 14 : 10,
                x: 0,
                y: colorScheme == .dark ? 6 : 4
            )
    }

    @ViewBuilder
    private var backgroundShape: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        switch style {
        case .standard:
            shape.fill(CalixTheme.Gradients.cardSurface(for: colorScheme))
        case .elevated:
            shape.fill(CalixTheme.Colors.cardSurfaceElevated)
        case .tinted(let tint):
            shape
                .fill(CalixTheme.Gradients.cardSurface(for: colorScheme))
                .overlay(shape.fill(tint.opacity(colorScheme == .dark ? 0.14 : 0.08)))
        case .glass:
            shape.fill(.ultraThinMaterial)
        }
    }

    @ViewBuilder
    private var borderShape: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        switch style {
        case .tinted(let tint):
            shape.strokeBorder(
                CalixTheme.Gradients.cardBorder(for: colorScheme, tint: tint),
                lineWidth: 1
            )
        default:
            shape.strokeBorder(
                CalixTheme.Gradients.cardBorder(for: colorScheme),
                lineWidth: colorScheme == .dark ? 1 : 0.75
            )
        }
    }

    private var shadowColor: Color {
        switch style {
        case .elevated:
            return Color.black.opacity(colorScheme == .dark ? 0.18 : 0.03)
        case .tinted(let tint):
            return tint.opacity(colorScheme == .dark ? 0.16 : 0.08)
        default:
            return Color.black.opacity(colorScheme == .dark ? 0.32 : 0.06)
        }
    }
}

extension View {
    /// Wraps content in a CalixControl surface card with hairline specular border and adaptive shadow.
    func routerCard(
        padding: CGFloat = CalixTheme.Spacing.lg,
        cornerRadius: CGFloat = CalixTheme.Radius.lg,
        style: RouterCardStyle = .standard
    ) -> some View {
        modifier(RouterCardModifier(padding: padding, cornerRadius: cornerRadius, style: style))
    }

    /// Applies the unified adaptive cool-slate canvas background behind scrollable dashboards.
    func routerCanvasBackground() -> some View {
        background(CalixTheme.Colors.canvas.ignoresSafeArea())
    }
}

// MARK: - Section Header

/// Crisp section header for scrollable card layouts with optional icon and trailing content.
struct CalixSectionHeader<Trailing: View>: View {
    let title: String
    var systemImage: String? = nil
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    init(
        _ title: String,
        systemImage: String? = nil,
        subtitle: String? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.systemImage = systemImage
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: CalixTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: CalixTheme.Spacing.xs) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(CalixTheme.Colors.accent)
                    }
                    Text(title)
                        .font(CalixTheme.Typography.sectionTitle)
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                }
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                }
            }
            Spacer(minLength: CalixTheme.Spacing.sm)
            trailing()
        }
        .accessibilityElement(children: .contain)
    }
}

extension CalixSectionHeader where Trailing == EmptyView {
    init(_ title: String, systemImage: String? = nil, subtitle: String? = nil) {
        self.init(title, systemImage: systemImage, subtitle: subtitle) {
            EmptyView()
        }
    }
}
