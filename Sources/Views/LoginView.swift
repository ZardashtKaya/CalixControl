import SwiftUI

struct LoginView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var allowAutoBiometric: Bool = true

    @State private var rememberCredentials = true
    @State private var showPassword = false
    @State private var didAttemptAutoBiometric = false

    @AppStorage("calix_auto_biometric_login") private var autoBiometricLogin = false
    @FocusState private var focusedField: LoginField?

    private enum LoginField: Hashable {
        case host
        case username
        case password
    }

    private var canSubmit: Bool {
        !store.isBusy
            && !store.host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !store.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !store.password.isEmpty
    }

    private var showsBiometricSignIn: Bool {
        store.hasSavedCredentials && store.canUseBiometrics
    }

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            ZStack {
                ambientCanvasBackground

                ScrollView {
                    VStack(spacing: CalixTheme.Spacing.xl) {
                        gatewayHeroCard

                        if let error = store.errorMessage {
                            ErrorBanner(
                                message: error,
                                title: "Unable to Connect",
                                onRetry: {
                                    Task { await performSignIn() }
                                },
                                onDismiss: {
                                    store.clearError()
                                }
                            )
                            .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        credentialsCard(store: $bindableStore)

                        actionButtons

                        localNetworkFootnote
                    }
                    .padding(.horizontal, CalixTheme.Spacing.lg)
                    .padding(.top, CalixTheme.Spacing.lg)
                    .padding(.bottom, CalixTheme.Spacing.xxl)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .animation(.snappy(duration: 0.28), value: store.errorMessage)
            .onAppear {
                Haptics.prepare()
            }
            .task {
                await attemptAutoBiometricSignInIfEligible()
            }
        }
    }

    // MARK: - Ambient Background

    private var ambientCanvasBackground: some View {
        ZStack {
            CalixTheme.Colors.canvas
                .ignoresSafeArea()

            GeometryReader { proxy in
                Circle()
                    .fill(CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.22 : 0.14))
                    .frame(width: proxy.size.width * 0.85, height: proxy.size.width * 0.85)
                    .blur(radius: 80)
                    .offset(x: -proxy.size.width * 0.22, y: -proxy.size.height * 0.16)

                Circle()
                    .fill(CalixTheme.Colors.band5GHz.opacity(colorScheme == .dark ? 0.14 : 0.10))
                    .frame(width: proxy.size.width * 0.72, height: proxy.size.width * 0.72)
                    .blur(radius: 75)
                    .offset(x: proxy.size.width * 0.42, y: proxy.size.height * 0.08)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    // MARK: - Gateway Hero Card

    private var gatewayHeroCard: some View {
        VStack(spacing: CalixTheme.Spacing.lg) {
            fiberRouterGraphic

            VStack(spacing: CalixTheme.Spacing.xs) {
                HStack(spacing: 6) {
                    StatusPulseDot(color: CalixTheme.Colors.healthy, size: 6, animate: true)
                    Text("DIRECT LOCAL WI-FI CONTROL")
                        .font(CalixTheme.Typography.badge)
                        .tracking(0.8)
                        .foregroundStyle(CalixTheme.Colors.accent)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.18 : 0.10),
                    in: Capsule()
                )

                Text("CalixControl")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(CalixTheme.Colors.textPrimary)

                Text("Pro telemetry, Wi-Fi tuning, and local gateway management for your Calix Fiber Router.")
                    .font(CalixTheme.Typography.cardSubtitle)
                    .foregroundStyle(CalixTheme.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .routerCard(
            padding: CalixTheme.Spacing.xl,
            cornerRadius: CalixTheme.Radius.xl,
            style: .tinted(CalixTheme.Colors.accent)
        )
    }

    private var fiberRouterGraphic: some View {
        ZStack(alignment: .center) {
            // Soft backlit halo
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.35 : 0.22),
                            CalixTheme.Colors.accent.opacity(0.0)
                        ],
                        center: .center,
                        startRadius: 8,
                        endRadius: 56
                    )
                )
                .frame(width: 112, height: 112)

            // Fiber router chassis badge with centered concentric signal rings
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(CalixTheme.Gradients.fiberAccent)
                    .frame(width: 78, height: 78)
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(.white.opacity(0.32), lineWidth: 1)
                    )
                    .shadow(
                        color: CalixTheme.Colors.accent.opacity(colorScheme == .dark ? 0.48 : 0.30),
                        radius: 16,
                        x: 0,
                        y: 8
                    )

                VStack(spacing: 5) {
                    Image(systemName: "wifi.router.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(.white)

                    HStack(spacing: 4) {
                        Capsule()
                            .fill(CalixTheme.Colors.healthy)
                            .frame(width: 12, height: 3)
                        Circle()
                            .fill(.white.opacity(0.85))
                            .frame(width: 3, height: 3)
                        Circle()
                            .fill(.white.opacity(0.60))
                            .frame(width: 3, height: 3)
                    }
                }
            }
            .frame(width: 78, height: 78)
            .background(alignment: .center) {
                if !reduceMotion {
                    ZStack(alignment: .center) {
                        PulsingSignalRing(diameter: 96, delay: 0.0)
                        PulsingSignalRing(diameter: 124, delay: 0.9)
                    }
                    .frame(width: 156, height: 156)
                    .allowsHitTesting(false)
                }
            }
        }
        .frame(width: 156, height: 124, alignment: .center)
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityHidden(true)
    }

    // MARK: - Credentials Form Card

    private func credentialsCard(store: Bindable<RouterStore>) -> some View {
        VStack(alignment: .leading, spacing: CalixTheme.Spacing.md) {
            CalixSectionHeader(
                "Gateway Credentials",
                systemImage: "key.horizontal.fill",
                subtitle: "Connect directly over your home LAN"
            )

            VStack(spacing: CalixTheme.Spacing.md) {
                inputRow(
                    title: "Gateway IP / Host",
                    systemImage: "network",
                    isFocused: focusedField == .host
                ) {
                    TextField("192.168.1.1", text: store.host)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.URL)
                        .submitLabel(.next)
                        .focused($focusedField, equals: .host)
                        .onSubmit { focusedField = .username }
                }

                inputRow(
                    title: "Account Username",
                    systemImage: "person.fill",
                    isFocused: focusedField == .username
                ) {
                    TextField("support", text: store.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.username)
                        .submitLabel(.next)
                        .focused($focusedField, equals: .username)
                        .onSubmit { focusedField = .password }
                }

                inputRow(
                    title: "Gateway Password",
                    systemImage: "lock.fill",
                    isFocused: focusedField == .password
                ) {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        Group {
                            if showPassword {
                                TextField("Enter router password", text: store.password)
                            } else {
                                SecureField("Enter router password", text: store.password)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.password)
                        .submitLabel(.go)
                        .focused($focusedField, equals: .password)
                        .onSubmit {
                            if canSubmit {
                                Task { await performSignIn() }
                            }
                        }

                        Button {
                            Haptics.light()
                            showPassword.toggle()
                        } label: {
                            Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                .font(.subheadline)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(showPassword ? "Hide password" : "Show password")
                    }
                }
            }

            Divider()
                .overlay(CalixTheme.Colors.cardBorder.opacity(0.6))

            Toggle(isOn: $rememberCredentials) {
                HStack(spacing: CalixTheme.Spacing.sm) {
                    Image(systemName: "key.icloud.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(CalixTheme.Colors.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Save in iOS Keychain")
                            .font(CalixTheme.Typography.cardTitle)
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                        Text("Stored securely on this device only")
                            .font(CalixTheme.Typography.caption)
                            .foregroundStyle(CalixTheme.Colors.textSecondary)
                    }
                }
            }
            .tint(CalixTheme.Colors.accent)
            .onChange(of: rememberCredentials) { _, _ in
                Haptics.selection()
            }

            if self.store.availableBiometry != .none {
                Toggle(isOn: $autoBiometricLogin) {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        Image(systemName: self.store.availableBiometry.systemImage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(CalixTheme.Colors.band5GHz)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Auto-Unlock with \(self.store.availableBiometry.displayName)")
                                .font(CalixTheme.Typography.cardTitle)
                                .foregroundStyle(CalixTheme.Colors.textPrimary)
                            Text("Prompt automatically on launch when saved")
                                .font(CalixTheme.Typography.caption)
                                .foregroundStyle(CalixTheme.Colors.textSecondary)
                        }
                    }
                }
                .tint(CalixTheme.Colors.accent)
                .onChange(of: autoBiometricLogin) { _, _ in
                    Haptics.selection()
                }
            }
        }
        .routerCard(padding: CalixTheme.Spacing.lg, cornerRadius: CalixTheme.Radius.lg)
    }

    private func inputRow<FieldContent: View>(
        title: String,
        systemImage: String,
        isFocused: Bool,
        @ViewBuilder field: () -> FieldContent
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(isFocused ? CalixTheme.Colors.accent : CalixTheme.Colors.textSecondary)

            HStack(spacing: CalixTheme.Spacing.sm) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isFocused ? CalixTheme.Colors.accent : CalixTheme.Colors.textTertiary)
                    .frame(width: 22)

                field()
                    .font(.subheadline)
                    .foregroundStyle(CalixTheme.Colors.textPrimary)
            }
            .padding(.horizontal, CalixTheme.Spacing.md)
            .padding(.vertical, 12)
            .background(
                CalixTheme.Colors.cardSurfaceElevated,
                in: RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CalixTheme.Radius.sm, style: .continuous)
                    .strokeBorder(
                        isFocused ? CalixTheme.Colors.accent : CalixTheme.Colors.cardBorder.opacity(0.8),
                        lineWidth: isFocused ? 1.5 : 0.75
                    )
            )
        }
    }

    // MARK: - Action Buttons

    private var actionButtons: some View {
        VStack(spacing: CalixTheme.Spacing.md) {
            Button {
                Task { await performSignIn() }
            } label: {
                HStack(spacing: CalixTheme.Spacing.sm) {
                    if store.isBusy {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.headline)
                    }
                    Text(store.isBusy ? "Connecting to Gateway…" : "Sign In to Gateway")
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(
                    CalixTheme.Gradients.fiberAccent,
                    in: RoundedRectangle(cornerRadius: CalixTheme.Radius.md, style: .continuous)
                )
                .shadow(
                    color: CalixTheme.Colors.accent.opacity(canSubmit ? (colorScheme == .dark ? 0.42 : 0.28) : 0.0),
                    radius: 14,
                    x: 0,
                    y: 6
                )
                .opacity(canSubmit ? 1.0 : 0.55)
            }
            .buttonStyle(TactileCardButtonStyle())
            .disabled(!canSubmit)

            if showsBiometricSignIn {
                Button {
                    Task { await performBiometricSignIn() }
                } label: {
                    HStack(spacing: CalixTheme.Spacing.sm) {
                        Image(systemName: store.availableBiometry.systemImage)
                            .font(.headline)
                            .foregroundStyle(CalixTheme.Colors.accent)
                        Text("Sign In with \(store.availableBiometry.displayName)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(CalixTheme.Colors.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .routerCard(
                        padding: 0,
                        cornerRadius: CalixTheme.Radius.md,
                        style: .standard
                    )
                }
                .buttonStyle(TactileCardButtonStyle())
                .disabled(store.isBusy)
            }
        }
    }

    private var localNetworkFootnote: some View {
        HStack(alignment: .top, spacing: CalixTheme.Spacing.sm) {
            Image(systemName: "lock.shield.fill")
                .font(.caption)
                .foregroundStyle(CalixTheme.Colors.healthy)
                .padding(.top, 2)
            Text("All traffic stays on your local Wi-Fi network directly between this device and your Calix gateway. No cloud relay is used.")
                .font(CalixTheme.Typography.caption)
                .foregroundStyle(CalixTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, CalixTheme.Spacing.xs)
    }

    // MARK: - Actions

    private func performSignIn() async {
        focusedField = nil
        Haptics.medium()
        await store.signIn(saveCredentials: rememberCredentials)
        if store.isAuthenticated {
            Haptics.success()
        } else if store.errorMessage != nil {
            Haptics.error()
        }
    }

    private func performBiometricSignIn() async {
        focusedField = nil
        Haptics.light()
        await store.signInWithBiometrics()
        if store.isAuthenticated {
            Haptics.success()
        } else if store.errorMessage != nil {
            Haptics.error()
        }
    }

    private func attemptAutoBiometricSignInIfEligible() async {
        guard allowAutoBiometric,
              !didAttemptAutoBiometric,
              !store.isAuthenticated,
              !store.isBusy,
              store.hasSavedCredentials,
              store.availableBiometry != .none,
              (autoBiometricLogin || store.biometricLockEnabled)
        else { return }

        didAttemptAutoBiometric = true
        await performBiometricSignIn()
    }
}

private struct PulsingSignalRing: View {
    let diameter: CGFloat
    let delay: Double

    @State private var isPulsing = false

    var body: some View {
        Circle()
            .stroke(CalixTheme.Colors.band5GHz, lineWidth: 1.5)
            .frame(width: diameter, height: diameter)
            .scaleEffect(isPulsing ? 1.22 : 0.86, anchor: .center)
            .opacity(isPulsing ? 0.0 : 0.35)
            .task {
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled else { return }
                withAnimation(
                    .easeOut(duration: 2.6)
                        .repeatForever(autoreverses: false)
                        .delay(delay)
                ) {
                    isPulsing = true
                }
            }
    }
}
