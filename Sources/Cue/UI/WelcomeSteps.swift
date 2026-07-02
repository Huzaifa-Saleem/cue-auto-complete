import SwiftUI

// MARK: - Auth

struct AuthStep: View {
    @ObservedObject var model: WelcomeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Welcome").font(.system(size: 26, weight: .bold))
            Text("Sign in to set up Cue and sync your preferences.")
                .font(.body).foregroundStyle(.secondary).padding(.top, 6)

            SignInWithAppleButton(model: model)
                .frame(height: 44)
                .padding(.top, 24)

            HStack {
                line; Text("or").font(.caption).foregroundStyle(.secondary); line
            }.padding(.vertical, 16)

            VStack(spacing: 10) {
                field("Full name", text: $model.name, icon: "person")
                field("Email", text: $model.email, icon: "envelope")
            }

            if let error = model.appleError {
                Text(error).font(.caption).foregroundStyle(.orange).padding(.top, 10)
            }

            Spacer()
            HStack {
                Spacer()
                PrimaryButton(title: "Continue", systemImage: "arrow.right") { model.signInEmail() }
                    .disabled(!model.email.contains("@"))
                    .opacity(model.email.contains("@") ? 1 : 0.5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var line: some View { Rectangle().fill(Theme.hairline).frame(height: 1) }

    private func field(_ placeholder: String, text: Binding<String>, icon: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 18)
            TextField(placeholder, text: text).textFieldStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Theme.selection, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.hairline))
    }
}

/// A native-looking "Continue with Apple" button (custom-drawn so it works even
/// where the entitlement isn't provisioned; it attempts real SIWA and falls back
/// to the email form on failure).
struct SignInWithAppleButton: View {
    @ObservedObject var model: WelcomeModel
    @State private var hover = false
    var body: some View {
        Button { model.signInApple() } label: {
            HStack(spacing: 8) {
                Image(systemName: "apple.logo")
                Text("Continue with Apple").fontWeight(.medium)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.black.opacity(hover ? 0.92 : 1), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Welcome

struct WelcomeStep: View {
    @ObservedObject var model: WelcomeModel
    @ObservedObject private var settings = AppSettings.shared
    var body: some View {
        StepScaffold(title: "Hi \(model.auth.account?.name.split(separator: " ").first.map(String.init) ?? "there") 👋",
                     subtitle: "Cue is your AI writing assistant — it works in every app on your Mac. Here’s what it does.") {
            VStack(alignment: .leading, spacing: 14) {
                bullet("text.cursor", "Autocomplete as you type", "Accepts with Tab, right where your cursor is.")
                bullet("text.badge.checkmark", "Rewrite & fix anything", "Select text and transform it instantly.")
                bullet("mic", "Dictate hands-free", "Speak and it types — on-device and private.")
            }
            Spacer()
            HStack { Spacer(); PrimaryButton(title: "Show me how", systemImage: "arrow.right") { model.advance() } }
        }
    }

    private func bullet(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(settings.accentPreset.solid.opacity(0.14)).frame(width: 38, height: 38)
                Image(systemName: icon).foregroundStyle(settings.accentPreset.solid)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.semibold)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Features / how it works

struct FeaturesStep: View {
    @ObservedObject var model: WelcomeModel
    @ObservedObject private var settings = AppSettings.shared
    var body: some View {
        StepScaffold(title: "Your shortcuts",
                     subtitle: "Four ways to use Cue anywhere. You can change these later in Settings.") {
            VStack(spacing: 10) {
                shortcut("Autocomplete", "Type, pause, press Tab to accept", keys: ["Tab"], icon: "text.cursor")
                shortcut("Command palette", "Suggestions, rewrite, dictate, Ask AI", keys: ["⌃", "⌥", "Space"], icon: "command")
                shortcut("Rewrite selection", "Professional, casual, fix grammar…", keys: ["⌃", "⌥", "K"], icon: "text.badge.checkmark")
                shortcut("Dictate", "Speak to type (on-device)", keys: ["⌃", "⌥", "D"], icon: "mic")
            }
            Spacer()
            HStack { Spacer(); PrimaryButton(title: "Continue", systemImage: "arrow.right") { model.advance() } }
        }
    }

    private func shortcut(_ title: String, _ subtitle: String, keys: [String], icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(settings.accentPreset.solid).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.semibold)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 4) {
                ForEach(keys, id: \.self) { key in
                    Text(key).font(.caption.monospaced())
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Theme.selection, in: RoundedRectangle(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.hairline))
                }
            }
        }
        .padding(12)
        .background(Theme.selection.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Permissions

struct PermissionsStep: View {
    @ObservedObject var model: WelcomeModel
    private let timer = Timer.publish(every: 1.2, on: .main, in: .common).autoconnect()
    var body: some View {
        StepScaffold(title: "Grant access",
                     subtitle: "Cue needs Accessibility to read the text field you’re typing in and to accept suggestions. Nothing is stored or sent without you.") {
            VStack(spacing: 12) {
                permissionCard("Accessibility", "Read the focused field & inject text",
                               granted: model.permissions.hasAccessibility) {
                    model.permissions.requestAccessibility(); model.permissions.openAccessibilitySettings()
                }
                permissionCard("Input Monitoring", "Detect the keys that trigger Cue",
                               granted: model.permissions.hasInputMonitoring) {
                    model.permissions.requestInputMonitoring(); model.permissions.openInputMonitoringSettings()
                }
            }
            .id(model.permissionTick)
            Spacer()
            HStack {
                Text(model.permissions.hasAccessibility ? "You’re good to go." : "You can also do this later.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                PrimaryButton(title: "Continue", systemImage: "arrow.right") { model.advance() }
            }
        }
        .onReceive(timer) { _ in model.permissionTick &+= 1 }
    }

    private func permissionCard(_ title: String, _ subtitle: String, granted: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(granted ? .green : .secondary)
                .font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.semibold)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !granted { Button("Grant", action: action).buttonStyle(.borderedProminent).controlSize(.small) }
        }
        .padding(13)
        .background(Theme.selection.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(granted ? Color.green.opacity(0.4) : Theme.hairline))
    }
}

// MARK: - API key

struct APIKeyStep: View {
    @ObservedObject var model: WelcomeModel
    var body: some View {
        StepScaffold(title: "Connect a brain",
                     subtitle: "Paste your OpenAI API key for the best quality — or skip and use the on-device model (private, offline).") {
            VStack(alignment: .leading, spacing: 10) {
                TextField("sk-…", text: $model.apiKeyDraft)
                    .textFieldStyle(.plain)
                    .font(.system(.body, design: .monospaced))
                    .padding(.horizontal, 12).padding(.vertical, 11)
                    .background(Theme.selection, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.hairline))
                Text("Stored securely in your Keychain. Get a key at platform.openai.com.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            HStack {
                Button("Skip for now") { model.advance() }.buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                PrimaryButton(title: "Continue", systemImage: "arrow.right") { model.advance() }
            }
        }
    }
}

// MARK: - Personalize

struct PersonalizeStep: View {
    @ObservedObject var model: WelcomeModel
    @ObservedObject private var settings = AppSettings.shared
    var body: some View {
        StepScaffold(title: "Make it yours",
                     subtitle: "Pick an accent. You can change everything later in Settings.") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(AccentPreset.allCases) { preset in
                    Button {
                        withAnimation(Theme.snappy) { settings.accentPreset = preset }
                    } label: {
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(preset.gradient)
                                .frame(height: 46)
                                .overlay(RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(.white, lineWidth: settings.accentPreset == preset ? 2.5 : 0))
                                .shadow(color: preset.solid.opacity(0.35), radius: 5, y: 2)
                            Text(preset.name).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .scaleEffect(settings.accentPreset == preset ? 1.05 : 1)
                }
            }
            Spacer()
            HStack {
                Spacer()
                PrimaryButton(title: "Start using Cue", systemImage: "checkmark") { model.finish() }
            }
        }
    }
}
