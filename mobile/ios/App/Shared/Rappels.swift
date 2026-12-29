import Foundation

// Les rappels de cet iPhone, sans interface : quand ils sonnent et ce qu'ils disent. Mêmes identifiants, heures et textes que src/scripts/native.ts, qui les
// programme encore quand une page du site est à l'écran : les deux se remplacent, jamais ne s'ajoutent. Prouvé par mobile/ios/tests/compte-test.swift.

enum Rappel: String, CaseIterable, Hashable {
    case weekend, daily, bons, nearby

    struct Notice: Equatable { let id: String; let title, body: String; let at: Date; let url: String }

    /// Les notifications que ce rappel occupe ; celles de « nearby » sont à NearbyPlugin.
    var ids: [String] {
        switch self {
        case .weekend: ["1001"]
        case .daily: (1100..<1114).map(String.init)
        case .bons: (1200..<1210).map(String.init)
        case .nearby: []
        }
    }

    /// Les quatorze prochaines pauses café, à 10 h, heure de l'iPhone. Le samedi est laissé au rappel du week-end s'il est allumé.
    static func daily(from now: Date, skipSaturday: Bool, calendar: Calendar = .current) -> [Notice] {
        var list: [Notice] = [], d = 0
        let today = calendar.startOfDay(for: now)
        while list.count < Rappel.daily.ids.count {
            defer { d += 1 }
            guard let day = calendar.date(byAdding: .day, value: d, to: today), let at = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day) else { continue }
            if at <= now || (skipSaturday && calendar.component(.weekday, from: at) == 7) { continue }
            let c = calendar.dateComponents([.year, .month, .day], from: at)
            var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
            let number = Int(utc.date(from: DateComponents(year: c.year, month: c.month, day: c.day))!.timeIntervalSince1970 / 86400)
            list.append(Notice(id: Rappel.daily.ids[list.count], title: "La pause café du jour", body: lines[number % lines.count], at: at, url: "https://wheres.coffee/fr/explore/"))
        }
        return list
    }

    /// Ce qui empêche la surveillance des cafés proches, dit avec le geste à faire (nearbyProblem, src/scripts/native.ts) ; sinon, combien elle en garde.
    /// `s` : NearbyPlugin.status().
    static func watch(_ s: [String: Any]) -> String {
        let is_ = { (key: String) in s[key] as? Bool == true }, failed = s["failed"] as? Int ?? 0, n = (s["cafes"] as? [Any])?.count ?? 0
        if !is_("notifications") { return "Les notifications sont coupées\u{00A0}: autorise-les dans Réglages, à la ligne «\u{00A0}Where’s?\u{00A0}»." }
        if !is_("location") { return "La position est coupée\u{00A0}: autorise-la «\u{00A0}Lorsque l’app est active\u{00A0}» dans Réglages, à la ligne «\u{00A0}Where’s?\u{00A0}»." }
        if !is_("precise") { return "La position est approximative\u{00A0}: active «\u{00A0}Position exacte\u{00A0}» dans Réglages, à la ligne «\u{00A0}Where’s?\u{00A0}»." }
        if !is_("lockScreen") { return "Les notifications n’apparaissent pas sur l’écran verrouillé\u{00A0}: change-le dans Réglages, à la ligne «\u{00A0}Where’s?\u{00A0}»." }
        if failed > 0 { return "Ton iPhone a refusé \(failed) café\(failed > 1 ? "s" : "") sur \(failed + n). Touche Actualiser." }
        return n == 0 ? "Aucun café à surveiller autour de toi pour l’instant." : "\(n) café\(n > 1 ? "s" : "") sous surveillance."
    }

    /// Un bon de GET /api/shop/ (`redemptions`).
    struct Bon { let title, cafe: String; let endsAt: Date
        init?(_ json: [String: Any]) {
            guard json["usedAt"] is NSNull || json["usedAt"] == nil, let title = json["title"] as? String, let cafe = json["cafeName"] as? String, let end = (json["endsAt"] as? String).flatMap(Self.date) else { return nil }
            // Comme offerText et offerCafe (src/lib/offers.ts) : « −5% », « The Coffee Liège · Yosh Club ».
            self.title = title.replacingOccurrences(of: #"(\d)\s+%"#, with: "$1%", options: .regularExpression).replacingOccurrences(of: #"(^|\s)[-–](?=\d+(?:[.,]\d+)?%)"#, with: "$1−", options: .regularExpression)
            self.cafe = cafe.replacingOccurrences(of: #"\s*\(([^()]+)\)\s*$"#, with: "\u{00A0}· $1", options: .regularExpression)
             endsAt = end
        }
        private static func date(_ s: String) -> Date? { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f.date(from: s) ?? ISO8601DateFormatter().date(from: s) }
    }
    /// Trois jours avant le dernier jour d'un bon à utiliser, à 11 h en Belgique ; une seule notification si plusieurs finissent le même jour.
    static func bons(_ all: [Bon], now: Date) -> [Notice] {
        let days = Dictionary(grouping: all) { Cafe.calendar.startOfDay(for: $0.endsAt.addingTimeInterval(-1)) } // la fin est exclue
        let coming = days.compactMap { last, bons -> (at: Date, last: Date, bons: [Bon])? in
            guard let day = Cafe.calendar.date(byAdding: .day, value: -3, to: last), let at = Cafe.calendar.date(bySettingHour: 11, minute: 0, second: 0, of: day), at > now else { return nil }
            return (at, last, bons)
        }.sorted { $0.at < $1.at }
        return zip(Rappel.bons.ids, coming).map { id, due in
            let until = Heure.day(due.last, now: now), one = due.bons.count == 1
            return Notice(id: id, title: one ? "Ton bon se termine bientôt" : "Tes bons se terminent bientôt",
                          body: one ? "Pas encore utilisé\u{00A0}? «\u{00A0}\(due.bons[0].title)\u{00A0}» chez \(due.bons[0].cafe), valable jusqu’au \(until)." : "Pas encore utilisés\u{00A0}? \(due.bons.count) bons sont valables jusqu’au \(until).",
                          at: due.at, url: "https://wheres.coffee/fr/passport/portefeuille/#bons")
        }
    }

    /// Les phrases de src/lib/coffee-lines.ts, dans le même ordre : tests/unit/native.test.ts échoue si les deux divergent.
    static let lines = [
        "Le café ne pose pas de questions. Il comprend.",
        "Rien n’est urgent tant que la tasse est pleine.",
        "Un café, c’est une réunion qui aurait pu bien se passer.",
        "Tu n’es pas en retard. Tu es en cours d’extraction.",
        "La vie est courte. L’espresso aussi. Coïncidence ?",
        "Ton café t’attend. Lui, au moins, il ne t’envoie pas de mails.",
        "Derrière chaque bonne idée, il y a une tasse vide.",
        "On ne procrastine pas, on laisse infuser.",
        "Le premier café réveille. Le deuxième pardonne.",
        "Garde ton calme et suis l’odeur.",
        "Un café froid, c’est juste un café qui t’a trop attendu.",
        "Le monde se divise en deux : ceux qui ont bu leur café, et ceux à qui il ne faut pas encore parler.",
        "Ta liste de tâches peut attendre. Ta mousse de lait, non.",
        "Le grain a été torréfié pour toi. Montre-toi à la hauteur.",
        "Parler de la pluie, d’accord. Mais avec un cappuccino.",
        "Personne n’a jamais regretté une pause café. On a vérifié, autour d’un café.",
        "Sortir prendre un café compte comme une randonnée. C’est nous qui fixons les règles.",
        "Le café de la machine du bureau te souhaite bonne chance.",
        "Un flat white n’a jamais demandé « on se fait un point ? ».",
        "Tu as survécu à la matinée. Ça se fête en tasse.",
        "Le sucre, c’est entre toi et ta cuillère.",
        "Quelque part, un barista dessine un cœur. Il est peut-être pour toi.",
        "Écran en veille, toi au comptoir : tout est en ordre.",
        "Dans le doute, commande la même chose que la table d’à côté.",
        "Un bon café ne règle rien. Mais il s’assied avec toi.",
        "Ton canapé te retient ? Le café, lui, te laisse partir.",
        "Il est toujours l’heure du café quelque part. Ici, par exemple.",
        "Le croissant est facultatif. Enfin, en théorie.",
        "Décaféiné ou pas, on ne juge pas. On regarde juste un peu.",
        "Aujourd’hui, sois comme la crema : tout en haut, sans forcer."
    ]
}
