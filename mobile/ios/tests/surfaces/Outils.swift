import XCTest

/// Ce que tous les gestes partagent : trouver une étiquette dans les deux langues, attendre, photographier, et laisser de quoi corriger en cas d'échec.
/// Les étiquettes viennent des tables de l'iOS 27.3 du simulateur (SpringBoardHome, PosterBoard, PosterKit, PosterUIFoundation, ChatKit), lues le 28/12/2026.
@MainActor class Recette: XCTestCase {
    static let app = "coffee.wheres.app"
    let accueil = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let papier = XCUIApplication(bundleIdentifier: "com.apple.PosterBoard")
    /// Notre app et ses extensions s'appellent « Where's? » ou « Where's Coffee? », avec l'une ou l'autre apostrophe.
    static let nous = "label BEGINSWITH[c] 'Where'"

    private let env = ProcessInfo.processInfo.environment
    /// Donnés par recette-surfaces.sh (TEST_RUNNER_WC_…). Le simulateur écrit directement sur le disque du Mac.
    var nom: String { env["WC_NOM"] ?? name.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "-", options: .regularExpression) }
    var sortie: URL { URL(fileURLWithPath: env["WC_SORTIE"] ?? NSTemporaryDirectory(), isDirectory: true) }
    func reglage(_ cle: String, _ defaut: String) -> String { env["WC_" + cle].flatMap { $0.isEmpty ? nil : $0 } ?? defaut }

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        executionTimeAllowance = 1200 // chaque lecture de l'écran d'accueil prend une seconde ou deux
    }

    private var constate = false
    nonisolated override func record(_ issue: XCTIssue) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                guard !constate else { return } // lire un arbre peut échouer à son tour : sans ce verrou, on tournerait en rond
                constate = true
                capture("echec")
                for (quoi, ou) in [("accueil", accueil), ("ecran-verrouille", papier)] where ou.state != .notRunning { arbre(ou, quoi) }
            }
        }
        super.record(issue)
    }

    // MARK: Garder

    /// « nom.png », ou « nom-suffixe.png ». Un élément donné : lui seul.
    func capture(_ suffixe: String? = nil, de element: XCUIElement? = nil) {
        let image = element.map { $0.screenshot() } ?? XCUIScreen.main.screenshot()
        ecrire(image.pngRepresentation, [nom, suffixe].compactMap { $0 }.joined(separator: "-") + ".png")
    }
    /// L'arbre d'accessibilité : l'étiquette ou l'identifiant qui a changé s'y lit tout de suite.
    func arbre(_ ou: XCUIApplication, _ quoi: String) { ecrire(Data(ou.debugDescription.utf8), "\(nom)-arbre-\(quoi).txt") }
    private func ecrire(_ data: Data, _ fichier: String) {
        do { try data.write(to: sortie.appendingPathComponent(fichier)) } catch {
            let piece = XCTAttachment(data: data, uniformTypeIdentifier: fichier.hasSuffix(".png") ? "public.png" : "public.plain-text")
            piece.name = fichier; piece.lifetime = .keepAlways; add(piece) // reste dans le .xcresult
        }
    }

    // MARK: Trouver

    /// Une des étiquettes, exacte aux espaces et traits d'union invisibles près (« Transpa­rent », «  Add Widget »).
    func etiquette(_ mots: [String], dans ou: XCUIElement, type: XCUIElement.ElementType = .any) -> XCUIElement {
        let formes = mots.flatMap { [$0, " " + $0, $0 + " "] } + (mots.contains("Transparent") ? ["Transpa\u{00AD}rent"] : [])
        return ou.descendants(matching: type).matching(NSPredicate(format: "label IN %@ OR identifier IN %@ OR title IN %@", formes, mots, formes)).firstMatch
    }
    /// Le premier qui paraît, dans l'ordre des apps données.
    func attendre(_ mots: [String], dans ou: [XCUIApplication]? = nil, type: XCUIElement.ElementType = .any, _ delai: TimeInterval = 6) -> XCUIElement? {
        let fin = Date().addingTimeInterval(delai), lieux = ou ?? [accueil, papier]
        repeat {
            for lieu in lieux where lieu === accueil || lieu.state == .runningForeground {
                let e = etiquette(mots, dans: lieu, type: type)
                if e.exists, !e.frame.isEmpty { return e }
            }
            pause(0.3)
        } while Date() < fin
        return nil
    }
    /// Touche une étiquette ; `quoi` dit ce qui manque si elle n'y est pas.
    @discardableResult func toucher(_ mots: [String], dans ou: [XCUIApplication]? = nil, type: XCUIElement.ElementType = .any, _ delai: TimeInterval = 6, facultatif: Bool = false, quoi: String = "") -> Bool {
        guard let e = attendre(mots, dans: ou, type: type, delai) else {
            if !facultatif { XCTFail("introuvable : \(mots.joined(separator: " / ")) \(quoi)") }
            return false
        }
        presser(e); return true
    }
    /// Un élément recouvert à moitié n'est pas « touchable » pour XCTest : on vise alors son centre.
    func presser(_ e: XCUIElement, _ duree: TimeInterval = 0) {
        let centre = e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        if duree > 0 { centre.press(forDuration: duree) } else if e.isHittable { e.tap() } else { centre.tap() }
    }
    func pause(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
    func point(_ x: Double, _ y: Double) -> XCUICoordinate { accueil.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }

    /// Position pour les widgets, activité en direct, notifications : on dit oui, s'il le demande. La demande est photographiée d'abord.
    func autoriser() {
        let oui = ["Allow", "Autoriser", "Allow While Using App", "Autoriser lorsque l’app est active", "Always Allow", "Toujours autoriser", "OK"]
        for fois in 1...3 {
            let alerte = accueil.alerts.firstMatch
            guard alerte.waitForExistence(timeout: 1.5) else { return }
            capture("demande\(fois)")
            let bouton = etiquette(oui, dans: alerte, type: .button)
            presser(bouton.exists ? bouton : alerte.buttons.element(boundBy: alerte.buttons.count - 1))
            pause(0.8)
        }
    }

    // MARK: Préparer

    /// L'app écrit la planche ou lance le tour (App/Ame/SurfacesGalerie.swift, Debug), dit « surface-prete », puis s'arrête : elle ne remplace pas ces données par celles du compte.
    func preparer(_ arguments: [String], arreter: Bool = true) {
        let app = XCUIApplication(bundleIdentifier: Self.app)
        app.launchArguments = ["-wc.v3.resume", "0"] + arguments
        app.launch()
        autoriser()
        let dit = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@", ["surface-prete", "surface-refus"])).firstMatch
        XCTAssert(dit.waitForExistence(timeout: 30), "l'app n'a pas répondu à \(arguments) : build Debug, et SurfacesReglages posé dans ShellView ?")
        XCTAssert(dit.identifier == "surface-prete", dit.label)
        if arreter { XCUIDevice.shared.press(.home); pause(1); app.terminate() }
    }
    /// Seulement dans les scènes qui changent de fond en route ; le fond d'une scène entière (FOND=sombre) est posé par recette-surfaces.sh.
    func fond(_ sombre: Bool) { XCUIDevice.shared.appearance = sombre ? .dark : .light; pause(1.5) }

    // MARK: L'écran

    /// Éteint puis rallume. `pressLockButton` n'est pas public ; à défaut, le volet du haut montre le même écran.
    func verrouiller() {
        let bouton = NSSelectorFromString("pressLockButton")
        if XCUIDevice.shared.responds(to: bouton) {
            XCUIDevice.shared.perform(bouton); pause(1.5)
            XCUIDevice.shared.perform(bouton); pause(1.5)
        } else { voletDuHaut() }
    }
    func voletDuHaut() { point(0.2, 0.002).press(forDuration: 0.05, thenDragTo: point(0.2, 0.9)); pause(1.2) }
    func rentrer() {
        XCUIDevice.shared.press(.home); pause(1)
        XCUIDevice.shared.press(.home); pause(1)
    }
}
