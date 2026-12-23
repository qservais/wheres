import AuthenticationServices
import Capacitor
import CryptoKit

// Connexion Apple et Google par les fenêtres du système (Google refuse sa page dans une webview). Rend un jeton d'identité ;
// c'est le serveur qui le vérifie et ouvre la session (src/pages/[lang]/connexion.astro).
@objc(SignInPlugin)
final class SignInPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "SignInPlugin"
    let jsName = "SignIn"
    let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "apple", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "google", returnType: CAPPluginReturnPromise)
    ]
    private struct Failed: Error {}
    private var appleCall: (call: CAPPluginCall, nonce: String)?
    private var webSession: ASWebAuthenticationSession?

    /// → { token, nonce, firstName, lastName }. Apple ne donne le nom qu'à la toute première connexion.
    @objc func apple(_ call: CAPPluginCall) {
        DispatchQueue.main.async { [self] in
            guard appleCall == nil else { return call.reject("Connexion déjà en cours", "CANCELED") }
            let nonce = Self.random()
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
            appleCall = (call, nonce)
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    /// { clientId } → { token, nonce }. Parcours « application installée » de Google : Safari du système, PKCE, aucun secret dans l'app.
    @objc func google(_ call: CAPPluginCall) {
        let suffix = ".apps.googleusercontent.com"
        guard let clientId = call.getString("clientId"), clientId.hasSuffix(suffix) else { return call.reject("Identifiant Google absent") }
        let scheme = "com.googleusercontent.apps." + clientId.dropLast(suffix.count)
        let redirect = scheme + ":/oauth2redirect"
        let verifier = Self.random(), state = Self.random(), nonce = Self.random()
        var url = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        url.queryItems = Self.items([
            "client_id": clientId, "redirect_uri": redirect, "response_type": "code", "scope": "openid email profile",
            "code_challenge": Self.base64url(Data(SHA256.hash(data: Data(verifier.utf8)))), "code_challenge_method": "S256",
            "state": state, "nonce": nonce, "prompt": "select_account"
        ])
        DispatchQueue.main.async { [self] in
            let session = ASWebAuthenticationSession(url: url.url!, callbackURLScheme: scheme) { [weak self] back, error in
                self?.webSession = nil
                if let error { return Self.reject(call, error, canceled: (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin) }
                let answer = back.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
                guard answer.first(where: { $0.name == "state" })?.value == state, let code = answer.first(where: { $0.name == "code" })?.value else {
                    return Self.reject(call, Failed(), canceled: answer.contains { $0.value == "access_denied" })
                }
                Task {
                    do {
                        let token = try await Self.exchange(["client_id": clientId, "code": code, "code_verifier": verifier, "grant_type": "authorization_code", "redirect_uri": redirect])
                        call.resolve(["token": token, "nonce": nonce])
                    } catch { Self.reject(call, error, canceled: false) }
                }
            }
            session.presentationContextProvider = self
            webSession = session
            if !session.start() {
                webSession = nil
                Self.reject(call, Failed(), canceled: false)
            }
        }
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
    /// « CANCELED » : la personne a refermé la fenêtre, le web n'affiche pas d'erreur.
    private static func reject(_ call: CAPPluginCall, _ error: Error, canceled: Bool) {
        call.reject("Connexion interrompue", canceled ? "CANCELED" : "FAILED", error)
    }
}

extension SignInPlugin: ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding, ASWebAuthenticationPresentationContextProviding {
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let (call, nonce) = appleCall else { return }
        appleCall = nil
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
            return Self.reject(call, Failed(), canceled: false)
        }
        call.resolve(["token": token, "nonce": nonce, "firstName": credential.fullName?.givenName ?? "", "lastName": credential.fullName?.familyName ?? ""])
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        guard let (call, _) = appleCall else { return }
        appleCall = nil
        Self.reject(call, error, canceled: (error as? ASAuthorizationError)?.code == .canceled)
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { bridge?.webView?.window ?? ASPresentationAnchor() }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { bridge?.webView?.window ?? ASPresentationAnchor() }
}
