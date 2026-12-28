import Foundation

/// Le champ dont parle un refus de « Pseudo et nom ». Une panne ne vise aucun champ : elle se dit en fin de formulaire.
enum IdentityField: Equatable {
    case handle, name
    init?(refusal text: String) {
        let t = text.lowercased()
        if t.contains("nom public") { self = .name } else if t.contains("pseudo") { self = .handle } else { return nil }
    }
}

// La connexion et le compte, sans interface : ce que répondent Better Auth, POST /api/me/settings/ et POST /api/account/delete/, et ce qu'on en dit.
// Aucun jeton, code ni adresse ne se garde ici. Prouvé en ligne de commande (mobile/ios/tests/compte-test.swift). Les écrans sont dans App/Account/.

/// Une adresse de connexion du site, ouverte par l'app : sa feuille native, puis l'endroit demandé.
enum LoginLink: Equatable {
    /// « /fr/connexion/?next=… »
    case sheet(next: String?)
    /// Le lien reçu par e-mail. Il ne sert qu'une fois : il part tel quel, une seule fois, et ne s'écrit nulle part.
    case magic(path: String, next: String?)

    init?(_ path: String) {
        guard let c = URLComponents(string: path) else { return nil }
        let value = { (name: String) in c.queryItems?.first { $0.name == name }?.value }
        switch SitePath.page(path) {
        case "/fr/connexion": self = .sheet(next: Self.safe(value("next")))
        case "/api/auth/magic-link/verify": self = .magic(path: path, next: Self.safe(value("callbackURL")))
        default: return nil
        }
    }
    /// Une page du site, jamais une autre origine, ni l'API, ni la connexion elle-même.
    static func safe(_ next: String?) -> String? {
        guard let next, let url = URL(string: next, relativeTo: Site.base)?.absoluteURL, let path = SitePath.of(url), path.hasPrefix("/fr/"), !SitePath.isLogin(path) else { return nil }
        return path
    }
}

/// Qui le site reconnaît, relu après chaque geste (GET /api/auth/get-session) : la seule preuve d'une connexion, d'une déconnexion ou d'une suppression.
enum WhoIs: Equatable {
    case unknown, guest
    /// `id` : le repère court que portent aussi les pages (`wc-me`). `since` : l'heure de la connexion.
    case member(id: String, since: Date)

    init(status: Int?, id: String?, since: Double?) {
        guard status == 200, let id else { self = .unknown; return }
        guard !id.isEmpty else { self = .guest; return }
        self = .member(id: id, since: Date(timeIntervalSince1970: (since ?? 0) / 1000))
    }
    var id: String? { if case .member(let id, _) = self { id } else { nil } }
    var since: Double { if case .member(_, let at) = self { at.timeIntervalSince1970 } else { 0 } }
    /// Le site n'efface un compte que si la connexion a moins d'un jour (guards.ts, recentLogin). Dix minutes de marge : le temps de confirmer.
    func recent(at now: Date) -> Bool { if case .member(_, let since) = self { now.timeIntervalSince(since) < 86400 - 600 } else { false } }
    /// Une connexion s'est-elle ouverte depuis `before` ? Un membre déjà connecté qui se reconnecte garde le même repère : seule l'heure le dit.
    func opened(since before: WhoIs) -> Bool {
        guard case .member(let id, let at) = self else { return false }
        if case .member(let old, let was) = before { return id != old || at > was }
        return before == .guest
    }
}

/// Le code à six chiffres et l'adresse, tels qu'on les tape ou qu'on les colle.
enum CodeMail {
    static let length = 6
    static func digits(_ typed: String) -> String { String(typed.filter { ("0"..."9").contains($0) }.prefix(length)) }
    static func email(_ typed: String) -> String? {
        let s = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.count <= 254 && s.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil ? s : nil
    }
    /// Entre deux codes : ce que dit le serveur s'il refuse (429), sinon une demi-minute, le temps que l'e-mail arrive. Le site n'en envoie
    /// que cinq par heure à la même adresse, puis refuse et dit combien attendre (`TOO_MANY_MAILS`) : autant ne pas les brûler.
    static func pause(retryAfter: Double?) -> Double { max(1, min(retryAfter ?? 30, 3600)) }
}

/// Un geste de connexion, et la phrase du site quand il échoue (connexion.astro).
enum LoginAsk: Equatable {
    case code, verify, apple, google, link

    /// `status` nil : pas de réponse.
    func said(_ status: Int?, code: String) -> String {
        guard let status else {
            return switch self {
            case .code: "Le service ne répond pas. Un code est peut-être parti\u{00A0}: regarde tes e-mails avant d’en redemander un."
            default: "Le service ne répond pas. Vérifie ta connexion, puis réessaie."
            }
        }
        if status == 429 { return self == .code ? "Trop de demandes. Attends un peu avant de réessayer." : "Trop de tentatives. Souffle une minute, puis réessaie." }
        switch self {
        case .code: return code == "INVALID_EMAIL" ? Self.badEmail : "L’envoi a échoué. Réessaie dans un instant."
        case .verify:
            switch code {
            case "INVALID_OTP": return "Ce code ne passe pas. Vérifie les 6 chiffres, ou demandes-en un nouveau."
            case "OTP_EXPIRED": return "Ce code a refroidi. Demandes-en un nouveau, il arrive en quelques secondes."
            case "TOO_MANY_ATTEMPTS": return "Trop d’essais avec ce code. Demandes-en un nouveau."
            default: return "La connexion a échoué. Réessaie dans un instant."
            }
        case .apple: return "La connexion avec Apple n’a pas abouti. Réessaie, ou reçois un code par e-mail."
        case .google: return "La connexion avec Google n’a pas abouti. Réessaie, ou reçois un code par e-mail."
        case .link: return "Ce lien a refroidi ou a déjà servi. Reçois un code à taper à la place."
        }
    }
    /// Cette adresse a reçu tous ses e-mails de l'heure (`TOO_MANY_MAILS`). La phrase du site, refaite ici avec ce qu'il reste vraiment à attendre.
    static func full(wait: Double) -> String {
        let m = max(1, Int((wait / 60).rounded(.up)))
        return "Trop de demandes pour cette adresse. Réessaie dans \(m)\u{00A0}minute\(m > 1 ? "s" : ""). Le dernier code reçu marche encore, pendant ses 10\u{00A0}minutes."
    }
    static let badEmail = "Cette adresse e-mail a l’air bancale. Vérifie-la\u{00A0}?"
}

/// La réponse à un réglage envoyé (POST /api/me/settings/, qui rend tous les réglages relus).
enum SettingReply: Equatable {
    case saved, signIn, refused(String)
    /// On ne sait pas s'il est enregistré : la lecture suivante le dira.
    case unknown

    init(status: Int?, body: [String: Any]) {
        switch status {
        case 200 where body["signedIn"] as? Bool == true: self = .saved
        case 401: self = .signIn
        case 409, 422: self = .refused(body["error"] as? String ?? "Le site a refusé ce réglage.")
        case 404, 405: self = .refused("Ce réglage ne peut pas encore se changer dans l’app.")
        default: self = .unknown
        }
    }
}

/// La réponse à « Supprimer définitivement ». Un succès se dit, il ne se devine pas : une panne ou un 401 ne prouvent rien.
enum DeleteReply: Equatable {
    case deleted, confirm, other, unknown
    init(status: Int?, body: [String: Any], at: String) {
        if status == 200, body["deleted"] as? Bool == true || at.contains("compte=supprime") { self = .deleted } // la seconde forme : le site d'avant la réponse JSON
        else if status == 403 && body["error"] as? String == "confirmer" || at.contains("erreur=confirmer") { self = .confirm }
        else if status == 409, body["error"] as? String == "autre_compte" { self = .other }
        else { self = .unknown }
    }
    /// Sans réponse claire, qui le site reconnaît encore.
    static func said(_ who: WhoIs) -> String {
        switch who {
        case .member: "Rien n’a été supprimé\u{00A0}: ton compte est toujours là. Réessaie."
        case .guest: "Le site n’a pas confirmé la suppression, mais ta session n’existe plus. Pour en être sûr, écris-nous\u{00A0}: contact@wheres.coffee."
        case .unknown: "Le service ne répond pas. On ne sait pas encore si ton compte est supprimé. Vérifie ta connexion, puis reviens ici."
        }
    }
}

/// Le membre de la session se connecte-t-il avec Apple (GET /api/auth/list-accounts) ? Sans réponse claire, on ne sait pas : jamais « non ».
enum AppleLink: Equatable {
    /// `others` : le compte s'ouvre aussi autrement (Google…).
    case user(String, others: Bool), none, unknown
    init(status: Int?, accounts: [[String: Any]]?) {
        guard status == 200, let accounts else { self = .unknown; return }
        guard let apple = accounts.first(where: { $0["providerId"] as? String == "apple" }) else { self = .none; return }
        self = (apple["accountId"] as? String).map { .user($0, others: accounts.contains { $0["providerId"] as? String != "apple" }) } ?? .unknown
    }
    /// Après la suppression : l'app ne garde aucun jeton Apple, elle ne peut donc pas retirer l'accès elle-même. nil : rien à faire.
    var farewell: String? {
        switch self {
        case .user: "Tu te connectais avec Apple. Il te reste à retirer l’accès de l’app dans les réglages de ton iPhone."
        case .unknown: "Si tu te connectais avec Apple, il te reste à retirer l’accès de l’app dans les réglages de ton iPhone."
        case .none: nil
        }
    }
}
