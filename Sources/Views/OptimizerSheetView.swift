import SwiftUI

struct OptimizerSheetView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var activeIssueID: String?
    @State private var isApplyingAll = false

    private var report: OptimizationReport {
        store.optimizationReport
    }

    private var safeIssues: [OptimizationIssue] {
        report.issues.filter { !$0.requiresReboot }
    }

    private var recommendedCount: Int {
        report.issues.count(where: { $0.severity == .recommended })
    }

    private var heroStatus: HealthStatus {
        report.isOptimal ? .healthy : .degraded
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CalixTheme.Spacing.lg) {
                    scoreHeroCard

                    if let error = store.errorMessage {
                        ErrorBanner(
                            message: error,
                            title: "Optimization Error",
                            onRetry: {
                                Task { await rescan() }
                            },
                            onDismiss: {
                                store.clearError()
                            }
                        )
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    if report.isOptimal {
                        optimalStateCard
                    } else {
                        findingsSection
                    }

                    safetyFootnote
                }
                .padding(.horizontal, CalixTheme.Spacing.lg)
                .padding(.top, CalixTheme.Spacing.sm)
                .padding(.bottom, report.isOptimal ? CalixTheme.Spacing.xxl : 108)
            }
            .routerCanvasBackground()
            .navigationTitle("Router Optimizer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Haptics.light()
                        Task { await rescan() }
                    } label: {
                        if store.isBusy && !store.isOptimizing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Rescan", systemImage: "arrow.clockwise")
                                .labelStyle(.iconOnly)
                        }
                    }
                    .disabled(store.isBusy || store.isOptimizing)
                    .accessibilityLabel("Rescan gateway configuration")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        Haptics.soft()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !safeIssues.isEmpty {
                    optimizeAllFooter
                }
            }
            .calixToast(
                message: store.toastMessage,
                style: store.errorMessage == nil ? .success : .warning,
                bottomPadding: safeIssues.isEmpty ? 20 : 96
            )
            .animation(.snappy(duration: 0.28), value: report.issues)
            .animation(.snappy(duration: 0.25), value: store.errorMessage)
        }
    }

    // MARK: - Hero Score Card

    private var scoreHeroCard: some View {
        HealthGaugeCard(
            title: report.isOptimal
                ? "Gateway Optimized"
                : "\(report.issues.count) Finding\(report.issues.count == 1 ? "" : "s") Detected",
            subtitle: report.isOptimal
                ? "Wi-Fi radios, WPA2-AES security, DNS, and firewall match best practices."
                : "Apply targeted performance and security improvements with zero gateway reboot.",
            status: heroStatus,
            score: Double(report.score) / 100.0,
            centerValue: "\(report.score)",
            centerLabel: "SCORE",
            indicators: [
                HealthIndicatorItem(
                    id: "high",
                    title: "High Impact",
                    value: "\(report.highImpactCount)",
                    status: report.highImpactCount > 0 ? .offline : .healthy,
                    systemImage: "exclamationmark.shield.fill"
                ),
                HealthIndicatorItem(
                    id: "recommended",
                    title: "Recommended",
                    value: "\(recommendedCount)",
                    status: recommendedCount > 0 ? .degraded : .healthy,
                    systemImage: "sparkles"
                ),
                HealthIndicatorItem(
                    id: "reboot",
                    title: "Reboot",
                    value: "None",
                    status: .healthy,
                    systemImage: "bolt.shield.fill"
                )
            ]
        )
    }

    // MARK: - Optimal Empty State

    private var optimalStateCard: some View {
        EmptyStateCard(
            title: "Peak Configuration Active",
            message: "All inspected Wi-Fi throughput, encryption, DNS resolver, and stateful firewall checks passed with no pending recommendations.",
            systemImage: "checkmark.seal.fill",
            tint: CalixTheme.Colors.healthy,
            actionTitle: "Rescan Gateway"
        ) {
            Task { await rescan() }
        }
    }

    // MARK: - Findings List

    private var findingsSection: some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Actionable Findings",
                systemImage: "wand.and.stars",
                subtitle: "Sorted by performance and security impact"
            )

            ForEach(report.issues) { issue in
                issueCard(issue)
            }
        }
    }

    private func issueCard(_ issue: OptimizationIssue) -> some View {
        let isThisFixing = activeIssueID == issue.id
        let severityTint = color(for: issue.severity)

        return VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            HStack(alignment: .center, spacing: CalixTheme.Spacing.sm) {
                categoryBadge(for: issue.category)

                Spacer(minLength: CalixTheme.Spacing.xs)

                Text(issue.severity.label.uppercased())
                    .font(CalixTheme.Typography.badge)
                    .tracking(0.4)
                    .foregroundStyle(severityTint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        severityTint.opacity(colorScheme == .dark ? 0.20 : 0.12),
                        in: Capsule()
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(severityTint.opacity(0.32), lineWidth: 0.75)
                    )
            }

            VStack(alignment: .leading, spacing: CalixTheme.Spacing.xs) {
                Text(issue.title)
                    .font(CalixTheme.Typography.sectionTitle)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(issue.detail)
                    .font(CalixTheme.Typography.cardSubtitle)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            changeComparisonStrip(current: issue.currentValue, target: issue.targetValue)

            HStack(alignment: .center, spacing: CalixTheme.Spacing.sm) {
                HStack(spacing: 4) {
                    Image(systemName: issue.requiresReboot ? "arrow.clockwise.circle.fill" : "bolt.slash.fill")
                        .font(.caption2.weight(.semibold))
                    Text(issue.requiresReboot ? "Requires Reboot" : "No Reboot")
                        .font(CalixTheme.Typography.caption)
                }
                .foregroundStyle(issue.requiresReboot ? CalixTheme.Colors.warning : CalixTheme.Colors.healthy)

                Spacer(minLength: CalixTheme.Spacing.sm)

                Button {
                    Task { await fixSingle(issue) }
                } label: {
                    HStack(spacing: 6) {
                        if isThisFixing {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "wrench.and.screwdriver.fill")
                                .font(.caption.weight(.semibold))
                        }
                        Text(isThisFixing ? "Applying…" : "Fix")
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                }
                .buttonStyle(.borderedProminent)
                .tint(CalixTheme.Colors.accent)
                .controlSize(.small)
                .disabled(store.isOptimizing)
            }
        }
        .routerCard(
            padding: CalixTheme.Spacing.lg,
            cornerRadius: CalixTheme.Radius.lg,
            style: issue.severity == .high ? .tinted(CalixTheme.Colors.warning) : .standard
        )
    }

    private func categoryBadge(for category: OptimizationCategory) -> some View {
        let tint = color(for: category)
        return HStack(spacing: 5) {
            Image(systemName: icon(for: category))
                .font(.system(size: 11, weight: .semibold))
            Text(category.rawValue)
                .font(CalixTheme.Typography.caption)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            tint.opacity(colorScheme == .dark ? 0.16 : 0.10),
            in: Capsule()
        )
    }

    private func changeComparisonStrip(current: String, target: String) -> some View {
        HStack(spacing: CalixTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text("CURRENT")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.5)
                    .foregroundStyle(CalixTheme.Colors.textTertiary)
                Text(current)
                    .font(CalixTheme.Typography.monoCaption)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "arrow.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(CalixTheme.Colors.accent)

            VStack(alignment: .trailing, spacing: 2) {
                Text("RECOMMENDED")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.5)
                    .foregroundStyle(CalixTheme.Colors.healthy)
                Text(target)
                    .font(CalixTheme.Typography.monoCaption)
                    .fontWeight(.semibold)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, CalixTheme.Spacing.md)
        .padding(.vertical, CalixTheme.Spacing.sm)
        .background(
            CalixTheme.Colors.cardSurfaceElevated,
            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
        )
    }

    // MARK: - Sticky Optimize All Footer

    private var optimizeAllFooter: some View {
        VStack(spacing: CalixTheme.Spacing.xs) {
            Button {
                Task { await fixAllSafely() }
            } label: {
                HStack(spacing: CalixTheme.Spacing.sm) {
                    if isApplyingAll || (store.isOptimizing && activeIssueID == nil) {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "wand.and.stars")
                            .font(.headline)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(isApplyingAll ? "Optimizing Gateway…" : "Optimize All Safely (No Reboot)")
                            .font(.subheadline.weight(.bold))
                        Text("Applies \(safeIssues.count) non-disruptive improvement\(safeIssues.count == 1 ? "" : "s")")
                            .font(.caption2)
                            .opacity(0.9)
                    }
                    Spacer(minLength: 0)
                    if !isApplyingAll {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .opacity(0.85)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, CalixTheme.Spacing.lg)
                .padding(.vertical, CalixTheme.Spacing.md)
                .frame(maxWidth: .infinity)
                .background(
                    CalixTheme.Gradients.fiberAccent,
                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
                )
                .shadow(
                    color: CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.40 : 0.28),
                    radius: 14,
                    x: 0,
                    y: 6
                )
            }
            .buttonStyle(TactileCardButtonStyle())
            .disabled(store.isOptimizing)
        }
        .padding(.horizontal, CalixTheme.Spacing.lg)
        .padding(.top, CalixTheme.Spacing.sm)
        .padding(.bottom, CalixTheme.Spacing.md)
        .background(
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(alignment: .top) {
                    Divider()
                }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private var safetyFootnote: some View {
        HStack(alignment: .top, spacing: CalixTheme.Spacing.sm) {
            Image(systemName: "checkmark.shield.fill")
                .font(.caption)
                .foregroundStyle(CalixTheme.Colors.healthy)
                .padding(.top, 2)
            Text("All optimizer actions apply live gateway configuration writes without rebooting your router. Existing Wi-Fi passwords are preserved.")
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, CalixTheme.Spacing.xs)
    }

    // MARK: - Actions

    private func rescan() async {
        await store.refreshAll()
        if store.errorMessage == nil {
            Haptics.light()
        } else {
            Haptics.error()
        }
    }

    private func fixSingle(_ issue: OptimizationIssue) async {
        Haptics.medium()
        activeIssueID = issue.id
        defer { activeIssueID = nil }

        await store.applyOptimization(issue)
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }

    private func fixAllSafely() async {
        Haptics.medium()
        isApplyingAll = true
        defer { isApplyingAll = false }

        await store.applyAllSafeOptimizations()
        if store.errorMessage == nil {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }

    // MARK: - Styling Helpers

    private func color(for severity: OptimizationSeverity) -> Color {
        switch severity {
        case .high: return CalixTheme.Colors.critical
        case .recommended: return CalixTheme.Colors.warning
        case .info: return CalixTheme.Colors.accent
        }
    }

    private func color(for category: OptimizationCategory) -> Color {
        switch category {
        case .wifiPerformance: return CalixTheme.Colors.band5GHz
        case .security: return CalixTheme.Colors.bandEthernet
        case .dnsSpeed: return CalixTheme.Colors.bandGuest
        case .networkHealth: return CalixTheme.Colors.healthy
        }
    }

    private func icon(for category: OptimizationCategory) -> String {
        switch category {
        case .wifiPerformance: return "wifi"
        case .security: return "lock.shield.fill"
        case .dnsSpeed: return "globe"
        case .networkHealth: return "checkmark.shield.fill"
        }
    }
}
