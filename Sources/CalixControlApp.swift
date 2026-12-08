import SwiftUI

@main
struct CalixControlApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @State private var store = RouterStore()
    @State private var hasSignedInDuringSession = false
    @State private var hasAutoPromptedLock = false
    @State private var isUnlockingBiometrics = false

    private var toastStyle: ToastStyle {
        guard let message = store.toastMessage?.lowercased() else { return .success }
        if message.contains("error") || message.contains("failed") {
            return .error
        }
        if message.contains("cancel") || message.contains("reboot") || message.contains("warning") {
            return .warning
        }
        return .success
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                Group {
                    if store.isAuthenticated {
                        MainTabView()
                            .transition(.opacity)
                    } else {
                        LoginView(allowAutoBiometric: !hasSignedInDuringSession)
                            .transition(.opacity)
                    }
                }

                if store.isAuthenticated && store.isAppLocked {
                    BiometricLockOverlay(
                        isUnlocking: isUnlockingBiometrics,
                        onUnlock: {
                            Task { await performBiometricUnlock() }
                        },
                        onSignOut: {
                            Haptics.warning()
                            store.signOut(clearSaved: false)
                        }
                    )
                    .transition(.opacity)
                    .zIndex(10)
                }
            }
            .environment(store)
            .tint(CalixTheme.Colors.accent)
            .calixToast(
                message: store.isAppLocked ? nil : store.toastMessage,
                style: toastStyle,
                bottomPadding: store.isAuthenticated ? 68 : 28
            )
            .animation(.easeInOut(duration: 0.25), value: store.isAuthenticated)
            .animation(.easeInOut(duration: 0.22), value: store.isAppLocked)
            .onAppear {
                Haptics.prepare()
            }
            .onChange(of: store.isAuthenticated) { _, isAuth in
                if isAuth {
                    hasSignedInDuringSession = true
                }
            }
            .onChange(of: store.isAppLocked) { _, locked in
                if !locked {
                    hasAutoPromptedLock = false
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .background:
                    store.lockIfBiometricEnabled()
                    hasAutoPromptedLock = false
                case .active:
                    if store.isAuthenticated && store.isAppLocked && !hasAutoPromptedLock && !isUnlockingBiometrics {
                        hasAutoPromptedLock = true
                        Task { await performBiometricUnlock() }
                    }
                case .inactive:
                    break
                @unknown default:
                    break
                }
            }
        }
    }

    private func performBiometricUnlock() async {
        guard !isUnlockingBiometrics else { return }
        isUnlockingBiometrics = true
        defer { isUnlockingBiometrics = false }

        Haptics.light()
        let unlocked = await store.unlockWithBiometrics(
            reason: "Unlock CalixControl to manage your gateway"
        )
        if unlocked {
            Haptics.success()
        } else {
            Haptics.error()
        }
    }
}

// MARK: - 5-Tab App Shell

struct MainTabView: View {
    private enum AppTab: Hashable {
        case overview
        case wifi
        case devices
        case network
        case system
    }

    @State private var selectedTab: AppTab = .overview

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView()
                .tabItem {
                    Label("Overview", systemImage: "gauge.with.dots.needle.67percent")
                }
                .tag(AppTab.overview)

            WiFiManagerView()
                .tabItem {
                    Label("Wi-Fi", systemImage: "wifi")
                }
                .tag(AppTab.wifi)

            DevicesView()
                .tabItem {
                    Label("Devices", systemImage: "laptopcomputer.and.iphone")
                }
                .tag(AppTab.devices)

            NetworkSettingsView()
                .tabItem {
                    Label("Network", systemImage: "network")
                }
                .tag(AppTab.network)

            ToolsView()
                .tabItem {
                    Label("System", systemImage: "wrench.and.screwdriver")
                }
                .tag(AppTab.system)
        }
        .tint(CalixTheme.Colors.accent)
        .onChange(of: selectedTab) { _, _ in
            Haptics.selection()
        }
    }
}

// MARK: - Biometric App Lock Overlay

private struct BiometricLockOverlay: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    let isUnlocking: Bool
    let onUnlock: () -> Void
    let onSignOut: () -> Void

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            CalixTheme.Colors.canvas
                .opacity(colorScheme == .dark ? 0.72 : 0.58)
                .ignoresSafeArea()

            VStack(spacing: CalixTheme.Spacing.xl) {
                Spacer()

                VStack(spacing: CalixTheme.Spacing.lg) {
                    ZStack {
                        Circle()
                            .fill(CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.22 : 0.14))
                            .frame(width: 92, height: 92)

                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(CalixTheme.Gradients.fiberAccent)
                            .frame(width: 68, height: 68)
                            .shadow(
                                color: CalixTheme.Colors.accent.opacity(0.35),
                                radius: 14,
                                x: 0,
                                y: 6
                            )

                        Image(systemName: store.availableBiometry.systemImage)
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(.white)
                    }

                    VStack(spacing: CalixTheme.Spacing.xs) {
                        Text("CalixControl Locked")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(CalixTheme.Colors.textPrimary)

                        Text("Authenticate with \(store.availableBiometry.displayName) to access \(store.systemIdentity?.model ?? store.host).")
                            .font(CalixTheme.Typography.cardSubtitle)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let error = store.errorMessage {
                        ErrorBanner(
                            message: error,
                            title: "Unlock Failed",
                            onDismiss: { store.clearError() }
                        )
                    }

                    Button {
                        onUnlock()
                    } label: {
                        HStack(spacing: CalixTheme.Spacing.sm) {
                            if isUnlocking {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: store.availableBiometry.systemImage)
                                    .font(.headline)
                            }
                            Text(isUnlocking ? "Authenticating…" : "Unlock with \(store.availableBiometry.displayName)")
                                .font(.headline)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            CalixTheme.Gradients.fiberAccent,
                            in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
                        )
                    }
                    .buttonStyle(TactileCardButtonStyle())
                    .disabled(isUnlocking)

                    Button("Sign Out", role: .destructive) {
                        onSignOut()
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.top, CalixTheme.Spacing.xxs)
                }
                .routerCard(
                    padding: CalixTheme.Spacing.xl,
                    cornerRadius: CalixTheme.Radius.xl,
                    style: .tinted(CalixTheme.Colors.accent)
                )
                .padding(.horizontal, CalixTheme.Spacing.xl)

                Spacer()
            }
        }
        .accessibilityAddTraits(.isModal)
    }
}
