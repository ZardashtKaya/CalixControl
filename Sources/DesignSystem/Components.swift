import SwiftUI

// MARK: - Live Status Pulse Dot

/// Subtle animated presence indicator dot that respects Reduce Motion.
struct StatusPulseDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    let color: Color
    var size: CGFloat = 8
    var animate: Bool = true

    var body: some View {
        ZStack {
            if animate && !reduceMotion {
                Circle()
                    .fill(color.opacity(0.35))
                    .frame(width: size * 2.1, height: size * 2.1)
                    .scaleEffect(isPulsing ? 1.15 : 0.7)
                    .opacity(isPulsing ? 0.0 : 0.75)
                    .animation(
                        .easeOut(duration: 1.8).repeatForever(autoreverses: false),
                        value: isPulsing
                    )
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .frame(width: size * 2.1, height: size * 2.1)
        .onAppear {
            if animate && !reduceMotion {
                isPulsing = true
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Health Gauge Card

/// Compact link/subsystem status item displayed inside `HealthGaugeCard`.
struct HealthIndicatorItem: Identifiable, Sendable, Hashable {
    let id: String
    let title: String
    let value: String
    let status: HealthStatus
    let systemImage: String

    init(
        id: String? = nil,
        title: String,
        value: String,
        status: HealthStatus,
        systemImage: String = "circle.fill"
    ) {
        self.id = id ?? title
        self.title = title
        self.value = value
        self.status = status
        self.systemImage = systemImage
    }
}

/// Hero gateway health banner featuring an animated circular ring gauge, live status pill,
/// primary telemetry readout, and optional subsystem chips (WAN, IPv4, 5 GHz, 2.4 GHz).
struct HealthGaugeCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let subtitle: String
    let status: HealthStatus
    /// Normalized health score in `0.0...1.0`.
    let score: Double
    var centerValue: String? = nil
    var centerLabel: String? = nil
    var indicators: [HealthIndicatorItem] = []
    var onTap: (() -> Void)? = nil

    private var clampedScore: Double {
        min(max(score, 0.0), 1.0)
    }

    private var formattedCenterValue: String {
        if let centerValue { return centerValue }
        return "\(Int((clampedScore * 100).rounded()))%"
    }

    var body: some View {
        Group {
            if let onTap {
                Button {
                    Haptics.light()
                    onTap()
                } label: {
                    cardContent
                }
                .buttonStyle(TactileCardButtonStyle())
            } else {
                cardContent
            }
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.lg) {
            HStack(alignment: .center, spacing: CalixTheme.Spacing.lg) {
                gaugeRing

                VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                    statusPill

                    Text(title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                        .lineLimit(2)

                    Text(subtitle)
                        .font(CalixTheme.Typography.cardSubtitle)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            if !indicators.isEmpty {
                Divider()
                    .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 74), spacing: CalixTheme.Spacing.sm)],
                    spacing: CalixTheme.Spacing.sm
                ) {
                    ForEach(indicators) { item in
                        indicatorChip(item)
                    }
                }
            }
        }
        .padding(CalixTheme.Spacing.lg)
        .background(
            RoundedRectangle(cornerRadius: CalixTheme.Radius.xl, style: .continuous)
                .fill(CalixTheme.Gradients.heroSurface(status: status, scheme: colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: CalixTheme.Radius.xl, style: .continuous)
                .strokeBorder(
                    CalixTheme.Gradients.cardBorder(for: colorScheme, tint: status.color),
                    lineWidth: 1
                )
        )
        .shadow(
            color: status.color.opacity(colorScheme == .dark ? 0.16 : 0.08),
            radius: 16,
            x: 0,
            y: 8
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(status.label), \(formattedCenterValue)")
        .accessibilityValue(subtitle)
    }

    private var gaugeRing: some View {
        ZStack {
            Circle()
                .stroke(
                    status.color.opacity(colorScheme == .dark ? 0.18 : 0.14),
                    lineWidth: 8
                )

            Circle()
                .trim(from: 0, to: clampedScore)
                .stroke(
                    AngularGradient(
                        colors: [status.color.opacity(0.65), status.color, status.color],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: status.color.opacity(0.45), radius: 6, x: 0, y: 0)
                .animation(reduceMotion ? nil : .spring(response: 0.65, dampingFraction: 0.8), value: clampedScore)

            VStack(spacing: 1) {
                Text(formattedCenterValue)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)

                Text(centerLabel ?? "HEALTH")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
            }
            .padding(.horizontal, 6)
        }
        .frame(width: 78, height: 78)
    }

    private var statusPill: some View {
        HStack(spacing: 5) {
            StatusPulseDot(
                color: status.color,
                size: 6,
                animate: status == .healthy
            )
            Text(status.label.uppercased())
                .font(CalixTheme.Typography.badge)
                .tracking(0.5)
                .foregroundStyle(status.color)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(status.color.opacity(colorScheme == .dark ? 0.18 : 0.12), in: Capsule())
    }

    private func indicatorChip(_ item: HealthIndicatorItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Circle()
                    .fill(item.status.color)
                    .frame(width: 6, height: 6)
                Text(item.title)
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .lineLimit(1)
            }
            Text(item.value)
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(CalixTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, CalixTheme.Spacing.sm)
        .padding(.vertical, CalixTheme.Spacing.sm)
        .background(
            CalixTheme.Colors.cardSurfaceElevated.opacity(colorScheme == .dark ? 0.72 : 0.85),
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
    }
}

// MARK: - Metric Tile

/// Compact stat card displaying an icon badge, animated numeric value, unit, and subtitle.
struct MetricTile: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let value: String
    var unit: String? = nil
    var subtitle: String? = nil
    let systemImage: String
    var tint: Color = CalixTheme.Colors.accent
    var badge: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack(alignment: .center) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 30, height: 30)
                    .background(
                        tint.opacity(colorScheme == .dark ? 0.20 : 0.12),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )

                Spacer(minLength: CalixTheme.Spacing.xs)

                if let badge, !badge.isEmpty {
                    Text(badge)
                        .font(CalixTheme.Typography.badge)
                        .foregroundStyle(tint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.11), in: Capsule())
                        .lineLimit(1)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value)
                        .font(CalixTheme.Typography.metricValue)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)

                    if let unit, !unit.isEmpty {
                        Text(unit)
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                            .lineLimit(1)
                    }
                }
                .animation(.snappy(duration: 0.28), value: value)

                Text(title)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .lineLimit(1)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .routerCard(padding: CalixTheme.Spacing.md, cornerRadius: CalixTheme.Radius.md)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue([value, unit, subtitle].compactMap { $0 }.joined(separator: " "))
    }
}

// MARK: - Signal Strength Badge

/// Renders a Wi-Fi client's RSSI dBm measurement as color-coded signal bars with optional dBm & quality tier.
struct SignalStrengthBadge: View {
    enum DisplayStyle: Sendable {
        /// Signal bars + dBm value only (tight rows).
        case compact
        /// Signal bars + quality word (`Excellent`, `Good`, `Fair`, `Weak`).
        case standard
        /// Signal bars + dBm value + quality word inside a soft pill.
        case detailed
    }

    @Environment(\.colorScheme) private var colorScheme

    let rssi: Int?
    var style: DisplayStyle = .detailed

    private var quality: SignalQuality? {
        rssi.map(SignalQuality.init(rssi:))
    }

    private var activeBars: Int {
        quality?.bars ?? 0
    }

    private var tint: Color {
        quality?.color ?? .secondary
    }

    var body: some View {
        HStack(spacing: 6) {
            signalBars

            if let rssi, let quality {
                switch style {
                case .compact:
                    Text("\(rssi) dBm")
                        .font(CalixTheme.Typography.monoCaption)
                        .monospacedDigit()
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                case .standard:
                    Text(quality.label)
                        .font(CalixTheme.Typography.badge)
                        .foregroundStyle(tint)
                case .detailed:
                    Text("\(rssi) dBm")
                        .font(CalixTheme.Typography.monoCaption)
                        .monospacedDigit()
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                    Text("·")
                        .font(CalixTheme.Typography.caption)
                        .foregroundStyle(CalixTheme.Colors.textTertiary)
                    Text(quality.label)
                        .font(CalixTheme.Typography.badge)
                        .foregroundStyle(tint)
                }
            } else {
                Text("—")
                    .font(CalixTheme.Typography.caption)
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
            }
        }
        .padding(.horizontal, style == .detailed ? 8 : 6)
        .padding(.vertical, style == .detailed ? 4 : 2)
        .background(
            tint.opacity(colorScheme == .dark ? 0.16 : 0.10),
            in: Capsule()
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var signalBars: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...4, id: \.self) { level in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(level <= activeBars ? tint : CalixTheme.Colors.textTertiary.opacity(0.32))
                    .frame(width: 3, height: CGFloat(4) + CGFloat(level) * 2.5)
            }
        }
        .frame(height: 14, alignment: .bottom)
    }

    private var accessibilityText: String {
        guard let rssi, let quality else { return "Signal strength unavailable" }
        return "Signal \(quality.label), \(rssi) dBm"
    }
}

// MARK: - Band Pill

/// Crisp pill badge identifying a Wi-Fi band (`5 GHz`, `2.4 GHz`, `Guest`) or wired `Ethernet` link.
struct BandPill: View {
    @Environment(\.colorScheme) private var colorScheme

    let band: NetworkBandKind
    var compact: Bool = false

    init(_ band: NetworkBandKind, compact: Bool = false) {
        self.band = band
        self.compact = compact
    }

    /// Convenience initializer that parses raw Calix strings (`"5GHz"`, `"2dot4g"`, `"Ethernet"`).
    init(rawLabel: String, compact: Bool = false) {
        self.band = NetworkBandKind(rawLabel: rawLabel)
        self.compact = compact
    }

    var body: some View {
        HStack(spacing: compact ? 3 : 4) {
            Image(systemName: band.systemImage)
                .font(.system(size: compact ? 9 : 10, weight: .bold))
            Text(band.title)
                .font(CalixTheme.Typography.badge)
                .lineLimit(1)
        }
        .foregroundStyle(band.color)
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, compact ? 3 : 4)
        .background(
            band.color.opacity(colorScheme == .dark ? 0.18 : 0.12),
            in: Capsule()
        )
        .overlay(
            Capsule()
                .strokeBorder(band.color.opacity(colorScheme == .dark ? 0.35 : 0.25), lineWidth: 0.75)
        )
        .accessibilityLabel("\(band.title) network")
    }
}

// MARK: - Quick Action Button

/// Tactile grid tile for high-frequency controls (Guest Wi-Fi, LED Stealth, WPS, Optimizer, Speed Check)
/// with active glow state, loading spinner, press-scale spring, and haptic feedback.
struct QuickActionButton: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    var subtitle: String? = nil
    let systemImage: String
    var tint: Color = CalixTheme.Colors.accent
    var isActive: Bool = false
    var isLoading: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(iconBackground)
                            .frame(width: 36, height: 36)

                        if isLoading {
                            ProgressView()
                                .controlSize(.small)
                                .tint(isActive ? .white : tint)
                        } else {
                            Image(systemName: systemImage)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(isActive ? .white : tint)
                        }
                    }

                    Spacer(minLength: CalixTheme.Spacing.xs)

                    if isActive {
                        StatusPulseDot(color: tint, size: 6, animate: !isLoading)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(CalixTheme.Typography.cardTitle)
                        .foregroundStyle(CalixTheme.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(isActive ? tint : CalixTheme.Colors.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(CalixTheme.Spacing.md)
            .background(tileBackground)
            .overlay(tileBorder)
            .shadow(
                color: isActive
                    ? tint.opacity(colorScheme == .dark ? 0.34 : 0.20)
                    : Color.black.opacity(colorScheme == .dark ? 0.24 : 0.05),
                radius: isActive ? 14 : 8,
                x: 0,
                y: isActive ? 6 : 3
            )
            .opacity(isDisabled ? 0.55 : 1.0)
        }
        .buttonStyle(TactileCardButtonStyle())
        .disabled(isDisabled || isLoading)
        .accessibilityLabel(title)
        .accessibilityValue(isLoading ? "In progress" : (isActive ? "On" : (subtitle ?? "Off")))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var iconBackground: AnyShapeStyle {
        if isActive {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [tint, tint.opacity(0.75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        }
        return AnyShapeStyle(tint.opacity(colorScheme == .dark ? 0.18 : 0.12))
    }

    @ViewBuilder
    private var tileBackground: some View {
        let shape = RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
        if isActive {
            shape
                .fill(CalixTheme.Gradients.cardSurface(for: colorScheme))
                .overlay(shape.fill(tint.opacity(colorScheme == .dark ? 0.20 : 0.11)))
        } else {
            shape.fill(CalixTheme.Gradients.cardSurface(for: colorScheme))
        }
    }

    @ViewBuilder
    private var tileBorder: some View {
        let shape = RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
        if isActive {
            shape.strokeBorder(
                LinearGradient(
                    colors: [tint.opacity(0.85), tint.opacity(0.30)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.25
            )
        } else {
            shape.strokeBorder(
                CalixTheme.Gradients.cardBorder(for: colorScheme),
                lineWidth: colorScheme == .dark ? 1 : 0.75
            )
        }
    }
}

/// Smooth spring press-scale button style for cards and quick-action tiles.
struct TactileCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

// MARK: - Empty State Card

/// Polished placeholder card for empty lists, disconnected views, or unpopulated tables.
struct EmptyStateCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let message: String
    let systemImage: String
    var tint: Color = CalixTheme.Colors.accent
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: CalixTheme.Spacing.md) {
            ZStack {
                Circle()
                    .fill(tint.opacity(colorScheme == .dark ? 0.16 : 0.10))
                    .frame(width: 60, height: 60)
                Image(systemName: systemImage)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(tint)
            }

            VStack(spacing: CalixTheme.Spacing.xs) {
                Text(title)
                    .font(CalixTheme.Typography.sectionTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .multilineTextAlignment(.center)

                Text(message)
                    .font(CalixTheme.Typography.cardSubtitle)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let actionTitle, let action {
                Button {
                    Haptics.light()
                    action()
                } label: {
                    Text(actionTitle)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, CalixTheme.Spacing.lg)
                        .padding(.vertical, CalixTheme.Spacing.sm)
                }
                .buttonStyle(.borderedProminent)
                .tint(tint)
                .padding(.top, CalixTheme.Spacing.xxs)
            }
        }
        .frame(maxWidth: .infinity)
        .routerCard(padding: CalixTheme.Spacing.xl, cornerRadius: CalixTheme.Radius.lg)
    }
}

// MARK: - Error Banner

/// High-contrast, non-blocking inline error banner with optional Retry and Dismiss actions.
struct ErrorBanner: View {
    @Environment(\.colorScheme) private var colorScheme

    let message: String
    var title: String = "Connection Issue"
    var onRetry: (() -> Void)? = nil
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: CalixTheme.Spacing.md) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(CalixTheme.Colors.critical)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(CalixTheme.Typography.cardTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)

                Text(message)
                    .font(CalixTheme.Typography.cardSubtitle)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let onRetry {
                    Button {
                        Haptics.light()
                        onRetry()
                    } label: {
                        Label("Retry", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(CalixTheme.Colors.critical)
                    .controlSize(.small)
                    .padding(.top, 4)
                }
            }

            Spacer(minLength: 0)

            if let onDismiss {
                Button {
                    Haptics.soft()
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CalixTheme.Colors.textSecondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss error")
            }
        }
        .routerCard(
            padding: CalixTheme.Spacing.md,
            cornerRadius: CalixTheme.Radius.md,
            style: .tinted(CalixTheme.Colors.critical)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title): \(message)")
    }
}

// MARK: - Toast Banner

/// Visual tone for transient `ToastBanner` notifications.
enum ToastStyle: Sendable, Hashable {
    case success
    case info
    case warning
    case error

    var color: Color {
        switch self {
        case .success: return CalixTheme.Colors.healthy
        case .info: return CalixTheme.Colors.accent
        case .warning: return CalixTheme.Colors.warning
        case .error: return CalixTheme.Colors.critical
        }
    }

    var systemImage: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }
}

/// Elevated floating capsule HUD banner for confirming router updates and live actions.
struct ToastBanner: View {
    @Environment(\.colorScheme) private var colorScheme

    let message: String
    var style: ToastStyle = .success

    var body: some View {
        HStack(spacing: CalixTheme.Spacing.sm) {
            Image(systemName: style.systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(style.color)

            Text(message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(CalixTheme.Colors.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, CalixTheme.Spacing.lg)
        .padding(.vertical, CalixTheme.Spacing.md)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(
                    style.color.opacity(colorScheme == .dark ? 0.45 : 0.35),
                    lineWidth: 1
                )
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.14),
            radius: 16,
            x: 0,
            y: 8
        )
        .padding(.horizontal, CalixTheme.Spacing.lg)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(message)
    }
}

extension View {
    /// Overlays a floating `ToastBanner` at the bottom of the screen with smooth entrance/exit transitions.
    func calixToast(
        message: String?,
        style: ToastStyle = .success,
        bottomPadding: CGFloat = 68
    ) -> some View {
        overlay(alignment: .bottom) {
            if let message, !message.isEmpty {
                ToastBanner(message: message, style: style)
                    .padding(.bottom, bottomPadding)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: message)
    }
}
