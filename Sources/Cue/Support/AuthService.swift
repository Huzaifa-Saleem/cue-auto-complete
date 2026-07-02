import AppKit
import AuthenticationServices

/// Manages the signed-in account. Currently backed locally (the profile is
/// stored in UserDefaults; no password is kept), architected so a remote
/// backend or full Sign in with Apple can drop in. Publishes `account` so the UI
/// reacts to sign-in / sign-out.
final class AuthService: NSObject, ObservableObject {
    static let shared = AuthService()

    @Published private(set) var account: Account?

    private let storageKey = "CueAccount"
    private var appleContinuation: ((Result<Account, Error>) -> Void)?
    private var appleController: ASAuthorizationController?   // retained until the callback fires

    private override init() {
        super.init()
        load()
    }

    var isAuthenticated: Bool { account != nil }

    // MARK: - Email (local)

    func signIn(name: String, email: String) {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        set(Account(name: trimmedName, email: trimmedEmail, provider: "email"))
    }

    func signOut() {
        account = nil
        UserDefaults.standard.removeObject(forKey: storageKey)
    }

    // MARK: - Sign in with Apple

    /// Attempt native Sign in with Apple. Requires the app to be provisioned for
    /// it; on failure the caller can fall back to the email form.
    func signInWithApple(completion: @escaping (Result<Account, Error>) -> Void) {
        appleContinuation = completion
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        appleController = controller     // retain until the delegate callback fires
        controller.performRequests()
    }

    private func finishApple(_ result: Result<Account, Error>) {
        appleContinuation?(result)
        appleContinuation = nil
        appleController = nil
    }

    // MARK: - Persistence

    private func set(_ account: Account) {
        self.account = account
        if let data = try? JSONEncoder().encode(account) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(Account.self, from: data) else { return }
        account = decoded
    }
}

extension AuthService: ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            finishApple(.failure(CueError.badResponse))
            return
        }
        let name = [credential.fullName?.givenName, credential.fullName?.familyName]
            .compactMap { $0 }.joined(separator: " ")
        let email = credential.email ?? "\(credential.user.prefix(8))@appleid.apple.com"
        let account = Account(name: name, email: email, provider: "apple")
        set(account)
        finishApple(.success(account))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        finishApple(.failure(error))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor()
    }
}
