import SwiftUI

/// Orchestrates the first-run experience: sign in → onboarding → done.
final class WelcomeModel: ObservableObject {
    enum Step: Int, CaseIterable {
        case auth, welcome, features, permissions, apiKey, personalize
    }

    @Published var step: Step
    @Published var name = ""
    @Published var email = ""
    @Published var apiKeyDraft = ""
    @Published var permissionTick = 0
    @Published var appleError: String?

    let auth = AuthService.shared
    let settings = AppSettings.shared
    let permissions: PermissionsManager
    var onFinish: () -> Void = {}

    init(permissions: PermissionsManager) {
        self.permissions = permissions
        self.step = AuthService.shared.isAuthenticated ? .welcome : .auth
    }

    /// Onboarding steps that have a progress dot (auth excluded).
    static let onboardingSteps: [Step] = [.welcome, .features, .permissions, .apiKey, .personalize]

    func advance() {
        withAnimation(Theme.spring) {
            switch step {
            case .auth: step = .welcome
            case .welcome: step = .features
            case .features: step = .permissions
            case .permissions: step = .apiKey
            case .apiKey: step = .personalize
            case .personalize: finish()
            }
        }
    }

    func back() {
        withAnimation(Theme.spring) {
            let all = Step.allCases
            if let i = all.firstIndex(of: step), i > 0, step != .welcome {
                step = all[i - 1]
            }
        }
    }

    func finish() {
        if !apiKeyDraft.trimmingCharacters(in: .whitespaces).isEmpty {
            settings.storedAPIKey = apiKeyDraft
        }
        settings.hasCompletedOnboarding = true
        onFinish()
    }

    func signInEmail() {
        guard email.contains("@") else { return }
        auth.signIn(name: name, email: email)
        advance()
    }

    func signInApple() {
        appleError = nil
        auth.signInWithApple { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success: self?.advance()
                case .failure: self?.appleError = "Sign in with Apple isn’t available on this build. Continue with email below."
                }
            }
        }
    }
}

struct WelcomeFlowView: View {
    @ObservedObject var model: WelcomeModel
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        HStack(spacing: 0) {
            hero.frame(width: 280)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 760, height: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(settings.accentPreset.solid)
    }

    // MARK: - Hero (left panel)

    private var hero: some View {
        ZStack(alignment: .topLeading) {
            HeroBackground(accent: settings.accentPreset)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    AppMark(size: 34)
                    Text(AppInfo.name).font(.title2.bold()).foregroundStyle(.white)
                }
                Text(AppInfo.tagline)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.top, 8)
                Spacer()
                if model.step != .auth {
                    progressDots
                }
            }
            .padding(26)
        }
    }

    private var progressDots: some View {
        HStack(spacing: 7) {
            ForEach(WelcomeModel.onboardingSteps, id: \.self) { s in
                Capsule()
                    .fill(.white.opacity(s == model.step ? 1 : 0.4))
                    .frame(width: s == model.step ? 20 : 7, height: 7)
                    .animation(Theme.spring, value: model.step)
            }
        }
    }

    // MARK: - Content (right panel)

    @ViewBuilder private var content: some View {
        ZStack {
            switch model.step {
            case .auth: AuthStep(model: model)
            case .welcome: WelcomeStep(model: model)
            case .features: FeaturesStep(model: model)
            case .permissions: PermissionsStep(model: model)
            case .apiKey: APIKeyStep(model: model)
            case .personalize: PersonalizeStep(model: model)
            }
        }
        .transition(.asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)))
        .id(model.step)
        .padding(34)
    }
}

// MARK: - Shared bits

/// The Cue mark (rounded graphite square + I-beam) drawn in SwiftUI.
struct AppMark: View {
    var size: CGFloat = 44
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(Theme.ink)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "text.cursor")
                    .font(.system(size: size * 0.5, weight: .medium))
                    .foregroundStyle(Color(red: 0.96, green: 0.95, blue: 0.93))
            )
    }
}

struct HeroBackground: View {
    let accent: AccentPreset
    @State private var animate = false
    var body: some View {
        ZStack {
            accent.gradient
            Circle().fill(.white.opacity(0.20)).frame(width: 240).blur(radius: 60)
                .offset(x: animate ? -50 : 40, y: animate ? -70 : 30)
            Circle().fill(.black.opacity(0.14)).frame(width: 200).blur(radius: 55)
                .offset(x: animate ? 60 : -30, y: animate ? 90 : -40)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 7).repeatForever(autoreverses: true)) { animate = true }
        }
    }
}

/// A primary action button with the accent gradient and a hover lift.
struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).fontWeight(.semibold)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20).padding(.vertical, 11)
            .background(AppSettings.shared.accentPreset.gradient, in: Capsule())
            .shadow(color: AppSettings.shared.accentPreset.solid.opacity(hover ? 0.5 : 0.3),
                    radius: hover ? 12 : 7, y: 4)
            .scaleEffect(hover ? 1.03 : 1)
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Theme.snappy) { hover = h } }
    }
}

struct StepScaffold<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 26, weight: .bold))
            Text(subtitle).font(.body).foregroundStyle(.secondary).padding(.top, 6)
            content().padding(.top, 22)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
