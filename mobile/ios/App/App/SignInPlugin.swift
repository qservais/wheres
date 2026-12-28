import AuthenticationServices
import Capacitor
import CryptoKit

// Connexion Apple et Google par les fenêtres du système (Google refuse sa page dans une webview). Rend un jeton d'identité ;
// c'est le serveur qui le vérifie et ouvre la session. Deux appelants : la feuille native (App/Account/), et la page du site par le pont.
@objc(SignInPlugin)
final class SignInPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "SignInPlugin"
    let jsName = "SignIn"
    let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "apple", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "google", returnType: CAPPluginReturnPromise)
    ]
    private let system = SystemSignIn()

    /// → { token, nonce, firstName, lastName }. Apple ne donne le nom qu'à la toute première connexion.
    @objc func apple(_ call: CAPPluginCall) { answer(call) { try await $0.apple() } }
    /// { clientId } → { token, nonce }.
    @objc func google(_ call: CAPPluginCall) { let id = call.getString("clientId") ?? ""; answer(call) { try await $0.google(clientId: id) } }

    /// « CANCELED » : la personne a refermé la fenêtre, le web n'affiche pas d'erreur.
    private func answer(_ call: CAPPluginCall, _ ask: @escaping @MainActor (SystemSignIn) async throws -> SystemSignIn.Proof) {
        Task { @MainActor in
            do {
                let p = try await ask(system)
                call.resolve(["token": p.token, "nonce": p.nonce, "firstName": p.firstName, "lastName": p.lastName])
            } catch { call.reject("Connexion interrompue", error is CancellationError ? "CANCELED" : "FAILED", error) }
        }
    }
}

/// Les deux fenêtres du système. Une à la fois ; refermée par la personne, elle rend CancellationError.
@MainActor final class SystemSignIn: NSObject {
    /// Une preuve à usage unique : elle va au serveur et ne se garde pas.
    struct Proof { let token, nonce: String; var firstName = "", lastName = "" }
    private struct Failed: Error {}
    private var appleTurn: (done: CheckedContinuation<Proof, Error>, nonce: String)?
    private var webSession: ASWebAuthenticationSession?

    nonisolated override init() { super.init() }

    func apple() async throws -> Proof {
        guard appleTurn == nil else { throw CancellationError() }
        let nonce = Self.random()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        return try await withCheckedThrowingContinuation { appleTurn = ($0, nonce); controller.performRequests() }
    }

    /// Parcours « application installée » de Google : Safari du système, PKCE, aucun secret dans l'app.
    func google(clientId: String) async throws -> Proof {
        let suffix = ".apps.googleusercontent.com"
        guard clientId.hasSuffix(suffix) else { throw Failed() }
        guard webSession == nil else { throw CancellationError() }
        let scheme = "com.googleusercontent.apps." + clientId.dropLast(suffix.count)
        let redirect = scheme + ":/oauth2redirect"
        let verifier = Self.random(), state = Self.random(), nonce = Self.random()
        var url = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        url.queryItems = Self.items([
            "client_id": clientId, "redirect_uri": redirect, "response_type": "code", "scope": "openid email profile",
            "code_challenge": Self.base64url(Data(SHA256.hash(data: Data(verifier.utf8)))), "code_challenge_method": "S256",
            "state": state, "nonce": nonce, "prompt": "select_account"
        ])
        defer { webSession = nil }
        let back: URL = try await withCheckedThrowingContinuation { (done: CheckedContinuation<URL, Error>) in
            var waiting: CheckedContinuation<URL, Error>? = done // une seule réponse, que la fenêtre s'ouvre ou non
            let session = ASWebAuthenticationSession(url: url.url!, callbackURLScheme: scheme) { back, error in
                if let back { waiting?.resume(returning: back) }
                else { waiting?.resume(throwing: (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin ? CancellationError() : error ?? Failed()) }
                waiting = nil
            }
            session.presentationContextProvider = self
            webSession = session
            if !session.start() { waiting?.resume(throwing: Failed()); waiting = nil }
        }
        let answer = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard answer.first(where: { $0.name == "state" })?.value == state, let code = answer.first(where: { $0.name == "code" })?.value else {
            throw answer.contains { $0.value == "access_denied" } ? CancellationError() : Failed()
        }
        return Proof(token: try await Self.exchange(["client_id": clientId, "code": code, "code_verifier": verifier, "grant_type": "authorization_code", "redirect_uri": redirect]), nonce: nonce)
    }

    private static func exchange(_ form: [String: String]) async throws -> String {
        struct Tokens: Decodable { let id_token: String }
        var body = URLComponents()
        body.queryItems = items(form)
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        // « + » vaut une espace dans un formulaire, et URLComponents le laisse tel quel.
        request.httpBody = Data((body.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        return try JSONDecoder().decode(Tokens.self, from: await URLSession.shared.data(for: request).0).id_token
    }

    private static func items(_ values: [String: String]) -> [URLQueryItem] { values.map { URLQueryItem(name: $0.key, value: $0.value) } }
    private static func base64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    /// 256 bits du générateur du système.
    private static func random() -> String { base64url(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }) }
}

extension SystemSignIn: ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding, ASWebAuthenticationPresentationContextProviding {
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let (done, nonce) = appleTurn else { return }
        appleTurn = nil
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential, let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else { return done.resume(throwing: Failed()) }
        done.resume(returning: Proof(token: token, nonce: nonce, firstName: credential.fullName?.givenName ?? "", lastName: credential.fullName?.familyName ?? ""))
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        guard let (done, _) = appleTurn else { return }
        appleTurn = nil
        done.resume(throwing: (error as? ASAuthorizationError)?.code == .canceled ? CancellationError() : error)
    }

    /// La fenêtre de l'app, pas celle de la webview : sous un écran natif, celle-ci n'en a pas.
    private var window: ASPresentationAnchor { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor() }
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { window }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { window }
}
