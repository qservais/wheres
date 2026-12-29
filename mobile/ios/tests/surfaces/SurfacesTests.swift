import XCTest

/// Les surfaces hors de l'app, sur l'écran d'accueil d'un vrai simulateur. Un test par scène de recette-surfaces.sh ; chacun repart de l'écran d'accueil.
@MainActor final class SurfacesTests: Recette {
    /// L'ordre de CafeWidgets et de leurs supportedFamilies : celui des pages de la galerie.
    private enum Objet: Int, CaseIterable { case proximitePetit, proximiteMoyen, stickersPetit, stickersMoyen, stickersGrand
        var nom: String { ["proximite-petit", "proximite-moyen", "stickers-petit", "stickers-moyen", "stickers-grand"][rawValue] }
    }

    // MARK: Écran d'accueil

    /// iOS demande la position pour les widgets à part, par-dessus l'app : répondre avant les captures d'écrans (recette-ame.sh).
    func testPermission() {
        let app = XCUIApplication(bundleIdentifier: Self.app)
        app.launchArguments = ["-wc.v3.resume", "0"]
        app.launch(); pause(6); autoriser()
        XCTAssertFalse(accueil.alerts.firstMatch.exists, "une demande d'iOS est restée à l'écran")
        app.terminate()
    }

    /// La galerie d'ajout : chaque page de notre app, avec son exemple.
    func testGalerie() {
        preparer(["-WCPlanche", reglage("PLANCHE", "pleine")])
        ouvrirGalerie()
        pause(8) // les aperçus se dessinent après l'ouverture : blancs avant
        for objet in Objet.allCases {
            pause(2.5); capture(objet.nom)
            if objet != Objet.allCases.last { pageSuivante() }
        }
    }

    /// Les cinq widgets posés, puis chaque apparence des icônes, page par page. WC_STYLES : « clair,sombre,teinte,transparent ».
    func testAccueil() {
        preparer(["-WCPlanche", reglage("PLANCHE", "pleine")])
        poser()
        for style in reglage("STYLES", "clair,sombre,teinte,transparent").split(separator: ",").map(String.init) {
            fond(style == "sombre")
            apparence(style)
            rentrer(); autoriser()
            pause(3) // le temps qu'iOS redemande un rendu
            var vues = 0, n = 0
            let total = chaquePage { ici in
                vues += 1; capture(vues == 1 ? style : "\(style)-page\(vues)")
                for widget in ici { n += 1; capture("\(style)-widget\(n)", de: widget) }
            }
            XCTAssert(total >= Objet.allCases.count, "\(total) de nos widgets à l'écran sur \(Objet.allCases.count)")
        }
        fond(false); apparence("clair"); rentrer()
    }

    /// Le widget ouvre l'écran promis : un café, Explorer ou le passeport.
    func testLiens() {
        preparer(["-WCPlanche", "pleine"])
        poser()
        let app = XCUIApplication(bundleIdentifier: Self.app)
        var n = 0
        for page in 0..<Self.pages where n < Objet.allCases.count {
            for i in 0..<Objet.allCases.count {
                rentrer(); for _ in 0..<page { tourner() }
                let ici = widgets()
                guard ici.indices.contains(i) else { break }
                n += 1; presser(ici[i])
                XCTAssert(app.wait(for: .runningForeground, timeout: 15), "le widget \(n) n'ouvre pas l'app")
                pause(8); capture("widget\(n)") // l'animation d'ouverture, puis l'écran
            }
        }
        XCTAssert(n >= Objet.allCases.count, "\(n) widgets essayés sur \(Objet.allCases.count)")
    }

    // MARK: Écran verrouillé

    func testVerrou() {
        preparer(["-WCPlanche", reglage("PLANCHE", "pleine")])
        verrouiller()
        if widgetsVerrou().isEmpty { poserVerrou() }
        for style in reglage("STYLES", "clair,sombre").split(separator: ",").map(String.init) {
            fond(style == "sombre")
            verrouiller(); capture(style)
            XCTAssertFalse(widgetsVerrou().isEmpty, "aucun de nos widgets sur l'écran verrouillé")
        }
        fond(false); rentrer()
    }

    // MARK: Notifications, raccourcis, partage

    /// Trois vraies notifications sur l'écran verrouillé, puis l'une d'elles ouverte avec son dessin.
    func testAvis() {
        let app = XCUIApplication(bundleIdentifier: Self.app)
        app.launchArguments = ["-wc.v3.resume", "0", "-WCAvis", "1"]
        app.launch(); pause(7); autoriser(); pause(1)
        verrouiller(); pause(15)
        // Au repos, iOS range la pile sous « 3 notifications » : on la rouvre.
        let pile = accueil.buttons.matching(NSPredicate(format: "label CONTAINS %@", "notifications")).firstMatch
        if pile.exists { presser(pile); pause(1.5) }
        capture("verrou")
        let avis = accueil.descendants(matching: .any).matching(identifier: "NotificationShortLookView").firstMatch
        guard avis.waitForExistence(timeout: 4) else { arbre(accueil, "avis"); return XCTFail("aucune notification à l'écran") }
        presser(avis); pause(1.5); capture("pile")
        let une = accueil.descendants(matching: .any).matching(identifier: "NotificationShortLookView").firstMatch
        if une.exists { une.press(forDuration: 1.2); pause(1.5); capture("ouverte") }
        rentrer()
    }

    /// L'appui long sur l'icône.
    func testRaccourcis() {
        rentrer()
        // Nos widgets portent le même nom que l'app : on tourne les pages jusqu'à son icône. Après la dernière vient la bibliothèque d'apps, où elle est aussi.
        var icone = notreIcone()
        for _ in 0..<Self.pages where icone == nil { tourner(); icone = notreIcone() }
        guard let icone else { arbre(accueil, "icones"); return XCTFail("l'icône de l'app n'est sur aucune page : seuls nos widgets portent son nom") }
        presser(icone, 1.4); pause(1.2); capture()
        // Le menu de l'icône, pas celui d'un widget : les trois titres d'Info.plist (UIApplicationShortcutItems), dans l'ordre déclaré ou l'inverse.
        let menu = accueil.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["Je suis sur place", "Passeport", "Carte"])).allElementsBoundByIndex.filter { visible($0) }
        if Set(menu.map(\.label)).count < 3 { arbre(accueil, "menu") }
        XCTAssertEqual(Set(menu.map(\.label)).count, 3, "les trois raccourcis ne sont pas au menu : \(menu.map(\.label))")
        XCTAssertNil(attendre(["Remove Widget", "Supprimer le widget", "Edit Widget", "Modifier le widget"], dans: [accueil], 0.5), "c'est le menu d'un widget")
        rentrer()
    }

    /// La vraie feuille d'iOS : un café, un sticker obtenu, WhatsApp, puis Photos. Membre du faux site (SITE=actif).
    func testPartage() {
        let app = XCUIApplication(bundleIdentifier: Self.app)
        let base = "http://127.0.0.1:" + reglage("PORT", "8791")
        /// `plus` : `-WCWhatsApp YES` montre le bouton de lot, que le simulateur n'a pas sans WhatsApp. L'envoi, lui, n'est jamais simulé.
        func ouvrir(_ pas: String, plus: [String] = []) {
            app.terminate()
            app.launchArguments = ["-wc.v3.resume", "0", "-WCAPIBase", base, "-WCStampBase", base, "-WCScript", pas] + plus
            app.launch(); pause(12)
        }
        func bouton(_ debut: String) {
            let b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", debut)).firstMatch
            guard b.waitForExistence(timeout: 6) else { arbre(app, "partage"); return XCTFail("bouton introuvable : \(debut)") }
            presser(b)
        }
        ouvrir("wait:3000;pushcafe:" + reglage("CAFE", "grain") + ";wait:4000")
        bouton("Partager"); pause(7); capture("cafe")
        let detail = "wait:3000;open:https://wheres.coffee/fr/passport/planche/;wait:3000;scroll:sticker:quartier:liege:guillemins;wait:2500"
        ouvrir(detail)
        capture("detail-sans-whatsapp") // deux gestes seulement : « Partager l'image », « Enregistrer dans Photos »
        bouton("Partager"); pause(7); capture("sticker")
        ouvrir(detail, plus: ["-WCWhatsApp", "YES"])
        capture("detail-whatsapp") // le troisième geste : « Ajouter un lot »
        bouton("Ajouter un lot"); pause(2); capture("whatsapp")
        ouvrir(detail)
        bouton("Enregistrer"); pause(2); capture("photos-demande"); autoriser(); pause(2); capture("photos")
        app.terminate()
    }

    // MARK: Coffee Tour

    /// WC_TOUR : marche, presque, fini, perime, double (voir SurfacesReglages). Compacte, étendue, puis écran verrouillé.
    func testTour() {
        let etat = reglage("TOUR", "marche")
        preparer(["-WCTour", etat], arreter: false)
        XCUIDevice.shared.press(.home); pause(2.5); autoriser()
        if etat == "perime" { pause(75) } // iOS déclare le contenu périmé à son rythme, pas à la seconde
        XCTAssert(tourVisible(), "le tour lancé n'est pas dans la Dynamic Island")
        capture(etat == "double" ? "minimale" : "compacte")
        // L'îlot est au milieu du haut, à la même hauteur sur tous les modèles qui l'ont. Sans îlot, le geste ne touche rien.
        accueil.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: accueil.frame.width / 2, dy: 32)).press(forDuration: 1.1)
        pause(1.2); capture("etendue")
        point(0.5, 0.75).tap(); pause(1)
        verrouiller(); capture("verrou")
        XCTAssert(tourVisible(), "le ticket du tour n'est pas sur l'écran verrouillé")
        // La première fois, iOS demande sous l'activité s'il peut continuer à en montrer.
        if toucher(["Allow", "Autoriser", "Always Allow", "Toujours autoriser"], dans: [accueil], type: .button, 1.5, facultatif: true) { pause(1); capture("verrou-autorise") }
        rentrer()
        preparer(["-WCTour", "arret"])
    }

    /// Dit par VoiceOver sur le ticket et dans l'îlot : « Coffee Tour, 2 sur 5 ».
    private func tourVisible() -> Bool {
        accueil.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Coffee Tour'")).firstMatch.waitForExistence(timeout: 4)
    }

    // MARK: iMessage

    /// WC_PLANCHE : pleine, une, vide, perdue.
    func testMessages() {
        preparer(["-WCPlanche", reglage("PLANCHE", "pleine")])
        let messages = XCUIApplication(bundleIdentifier: "com.apple.MobileSMS")
        messages.terminate(); messages.launch()
        defer { arbre(messages, "messages") }
        for _ in 0..<3 where !toucher(["Continue", "Continuer", "OK", "Not Now", "Plus tard"], dans: [messages], type: .button, 1, facultatif: true) { break } // nouveautés
        ouvrirConversation(messages)
        // Son nom change d'une version d'iOS à l'autre : à défaut, le bouton à gauche du champ, en bas.
        if !toucher(["plusButton", "Add", "Ajouter", "Apps"], dans: [messages], type: .button, 3, facultatif: true) {
            let cadre = messages.frame
            let plus = messages.buttons.allElementsBoundByIndex.first { $0.exists && $0.frame.midY > cadre.height * 0.85 && $0.frame.midX < cadre.width * 0.25 }
            if let plus { presser(plus) } else { messages.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.945)).tap() }
        }
        pause(1.2)
        // Le toucher a pu tomber sur un bouton homonyme sans ouvrir le menu : on vise alors le « + » lui-même.
        let ouvert = ["Photos", "Camera", "Appareil photo", "Stickers", "Autocollants"].contains { messages.descendants(matching: .any)[$0].exists }
        if !ouvert { messages.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.945)).tap(); pause(1.5) }
        capture("menu")
        var nous = messages.descendants(matching: .any).matching(NSPredicate(format: Self.nous))
        for _ in 0..<4 where !visible(nous.firstMatch) {
            if !toucher(["More", "Plus"], dans: [messages], type: .button, 0.6, facultatif: true) { messages.swipeUp() }
            pause(0.8); nous = messages.descendants(matching: .any).matching(NSPredicate(format: Self.nous))
        }
        XCTAssert(visible(nous.firstMatch), "notre extension n'est pas dans le menu de Messages")
        capture("menu-nous")
        presser(nous.firstMatch)
        pause(5); capture("compacte")
        // La poignée du volet : tirée vers le haut, l'extension prend tout l'écran.
        messages.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.632)).press(forDuration: 0.05, thenDragTo: messages.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)))
        pause(1.5); capture("grande")
        fond(false)
    }

    // MARK: Gestes de l'écran d'accueil

    private func visible(_ e: XCUIElement) -> Bool { e.exists && !e.frame.isEmpty && accueil.frame.contains(CGPoint(x: e.frame.midX, y: e.frame.midY)) }

    /// Nos widgets de la page visible, de haut en bas : l'icône de l'app porte le même nom, sa taille la trahit.
    private func widgets() -> [XCUIElement] {
        accueil.descendants(matching: .any).matching(NSPredicate(format: "(elementType == %d OR elementType == %d) AND " + Self.nous, XCUIElement.ElementType.icon.rawValue, XCUIElement.ElementType.button.rawValue))
            .allElementsBoundByIndex.filter { $0.frame.width > 110 && visible($0) }
            .sorted { ($0.frame.minY.rounded(), $0.frame.minX) < ($1.frame.minY.rounded(), $1.frame.minX) }
            .reduce(into: []) { gardes, e in if !gardes.contains(where: { $0.frame.contains(CGPoint(x: e.frame.midX, y: e.frame.midY)) }) { gardes.append(e) } } // un bouton dans un widget déjà compté
    }
    /// L'icône de l'app sur la page visible, jamais un widget : même nom, mais de la taille d'une icône (60 pt environ, un petit widget en fait 150) et à peu près carrée.
    private func notreIcone() -> XCUIElement? {
        accueil.icons.matching(NSPredicate(format: Self.nous)).allElementsBoundByIndex.first { visible($0) && $0.frame.width < 110 && $0.frame.height < 110 }
    }
    private static let pages = 6
    private func tourner() { glisser(0.8) }
    /// Passe sur chaque page, depuis la première, et s'arrête quand tous nos widgets sont vus : cinq ne tiennent pas sur une seule. Rend leur nombre.
    @discardableResult private func chaquePage(_ faire: ([XCUIElement]) -> Void = { _ in }) -> Int {
        rentrer()
        var total = 0
        for page in 0..<Self.pages {
            if page > 0 { tourner() }
            let ici = widgets()
            if !ici.isEmpty { total += ici.count; faire(ici) }
            if total >= Objet.allCases.count { break }
        }
        return total
    }

    private var enEdition: Bool { attendre(["Edit", "Modifier", "Done", "OK"], dans: [accueil], type: .button, 0.8) != nil }
    private func editer() {
        rentrer()
        if enEdition { return }
        // Le menu d'une icône d'app mène au même endroit que l'appui long sur le vide, sans chercher où est le vide.
        let icone = accueil.icons.allElementsBoundByIndex.first { visible($0) && $0.frame.width < 110 && $0.frame.maxY < accueil.frame.height * 0.85 }
            ?? widgets().first ?? accueil.icons.firstMatch // une page pleine de widgets n'a plus d'icône : le menu d'un widget convient aussi
        presser(icone, 1.3); pause(0.8)
        if !toucher(["Edit Home Screen", "Modifier l’écran d’accueil"], dans: [accueil], 2, facultatif: true) {
            rentrer(); presser(icone, 3.5) // l'appui prolongé passe outre le menu
        }
        pause(1)
        XCTAssert(enEdition, "l'écran d'accueil n'est pas passé en modification")
    }
    private func menuModifier(_ choix: [String]) {
        editer()
        toucher(["Edit", "Modifier"], dans: [accueil], type: .button, quoi: "en haut à gauche, en modification")
        pause(0.8); toucher(choix, dans: [accueil], quoi: "dans le menu Modifier")
        pause(1.5)
    }

    private func ouvrirGalerie() {
        menuModifier(["Add Widget", "Ajouter un widget"])
        let champ = accueil.searchFields.firstMatch
        if champ.waitForExistence(timeout: 5) { presser(champ); pause(0.6); champ.typeText("Where"); pause(1.5) }
        let nous = accueil.cells.matching(NSPredicate(format: Self.nous)).firstMatch
        let ligne = nous.waitForExistence(timeout: 4) ? nous : accueil.descendants(matching: .any).matching(NSPredicate(format: Self.nous + " AND elementType != %d", XCUIElement.ElementType.icon.rawValue)).firstMatch
        XCTAssert(ligne.waitForExistence(timeout: 6), "l'app n'est pas dans la galerie de widgets : la lancer une fois, puis attendre une minute")
        presser(ligne); pause(1.5)
        XCTAssert(attendre(["Add Widget", "Ajouter le widget"], dans: [accueil], type: .button) != nil, "la fiche de nos widgets ne s'est pas ouverte")
    }
    /// Un glissé trop lent, ou un simulateur chargé, laisse la page en place : on relit le repère et on recommence.
    private func pageSuivante() { glisser(0.6) }
    private func repere() -> String { accueil.pageIndicators.allElementsBoundByIndex.compactMap { visible($0) ? $0.value as? String : nil }.joined(separator: "|") }
    private func glisser(_ y: Double) {
        let avant = repere()
        for _ in 0..<4 {
            point(0.88, y).press(forDuration: 0.02, thenDragTo: point(0.08, y), withVelocity: .fast, thenHoldForDuration: 0); pause(1)
            if avant.isEmpty || repere() != avant { return }
        }
    }

    /// Ajoute les cinq, s'ils n'y sont pas. Le dernier posé arrive en haut de la première page : dans cet ordre, les deux petits se retrouvent côte à côte,
    /// les moyens dessous, et le grand passe à la page suivante.
    private func poser() {
        let deja = chaquePage()
        if deja >= Objet.allCases.count { return }
        XCTAssert(deja == 0, "\(deja) de nos widgets déjà posés sur \(Objet.allCases.count) : un ajout s'est arrêté en route, relancer avec -r")
        for objet in [Objet.stickersGrand, .stickersMoyen, .proximiteMoyen, .stickersPetit, .proximitePetit] {
            ouvrirGalerie()
            for _ in 0..<objet.rawValue { pageSuivante() }
            toucher(["Add Widget", "Ajouter le widget"], dans: [accueil], type: .button)
            pause(1.5); autoriser()
        }
        rentrer()
    }

    /// Personnaliser : Par défaut, Sombre, Transparent, Teinté (iOS 26 et suivants ; « Clair » sur iOS 18).
    private func apparence(_ style: String) {
        menuModifier(["Customize", "Personnaliser"])
        // « Par défaut » d'abord : à côté de Transparent et Teinté, la même feuille a aussi un choix « Clair ».
        if style != "clair" || !toucher(["Default", "Par défaut"], dans: [accueil], 4, facultatif: true) {
            let mots = ["clair": ["Light", "Clair"], "sombre": ["Dark", "Sombre"], "teinte": ["Tinted", "Teinté"], "transparent": ["Clear", "Transparent"]][style] ?? [style]
            toucher(mots, dans: [accueil], quoi: "dans la feuille Personnaliser")
        }
        pause(1.2); capture("\(style)-reglage")
        point(0.5, 0.25).tap(); pause(0.8) // hors de la feuille : elle se ferme
    }

    // MARK: Gestes de l'écran verrouillé

    private func widgetsVerrou() -> [XCUIElement] {
        [accueil, papier].filter { $0 === accueil || $0.state == .runningForeground }.flatMap {
            $0.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'coffee.wheres.app.widget:'")).allElementsBoundByIndex
        }.filter { visible($0) && $0.frame.height < 100 } // ceux de l'écran d'accueil, plus hauts, ne comptent pas
    }

    /// Appui long, Personnaliser, Écran verrouillé, Ajouter des widgets, nos deux rectangles, puis la ligne au-dessus de l'heure.
    private func poserVerrou() {
        point(0.5, 0.45).press(forDuration: 1.6); pause(1.5)
        toucher(["Customize", "Personnaliser"], quoi: "sous l'écran verrouillé")
        pause(1.5)
        toucher(["Lock Screen", "Écran verrouillé"], 3, facultatif: true); pause(1.5)
        capture("reglage")
        choisirVerrou(["grouped-widgets-reticle-view", "Add Widgets", "Ajouter des widgets", "Add Widget", "Ajouter un widget", "Ajouter le widget"], combien: 2)
        // La ligne : l'emplacement de la date. Facultatif, son étiquette est la date du jour.
        if let date = attendre(["inline-widget-reticle-view", "lockscreen-date-view"], 1.5) {
            presser(date); pause(1.5)
            if let ligne = notreLigne() { presser(ligne); pause(1); presserPremierRectangle(); fermerGalerie() } else { fermerGalerie() }
        }
        toucher(["editing-done", "posterboard-face-editor-accept-button", "Done", "OK"], type: .button, quoi: "pour garder l'écran verrouillé"); pause(1.5)
        toucher(["Set as Wallpaper Pair", "Définir comme paire de fonds d’écran"], 2.5, facultatif: true); pause(2)
        point(0.5, 0.45).tap(); pause(1.5)
    }
    private func choisirVerrou(_ ouvrir: [String], combien: Int) {
        toucher(ouvrir, quoi: "la case des widgets"); pause(1.5)
        guard let ligne = notreLigne() else { return XCTFail("notre app n'est pas dans la galerie de l'écran verrouillé") }
        presser(ligne); pause(1.2); capture("galerie")
        for i in 0..<combien {
            if i > 0 { pageSuivante() }
            presserPremierRectangle()
        }
        fermerGalerie()
    }
    private func notreLigne() -> XCUIElement? {
        for _ in 0..<6 {
            for ou in [papier, accueil] where ou === accueil || ou.state == .runningForeground {
                let e = ou.cells.matching(NSPredicate(format: Self.nous)).firstMatch
                if visible(e) { return e }
                let texte = ou.staticTexts.matching(NSPredicate(format: Self.nous)).firstMatch
                if visible(texte), texte.frame.minY > accueil.frame.height * 0.45 { return texte }
            }
            point(0.5, 0.9).press(forDuration: 0.05, thenDragTo: point(0.5, 0.62)); pause(0.8)
        }
        return nil
    }
    /// Dans la fiche de l'app, les aperçus portent « Where's?, <nom du widget> » : le plus large d'abord (rectangle). À défaut, le milieu du volet.
    private func presserPremierRectangle() {
        for ou in [papier, accueil] where ou === accueil || ou.state == .runningForeground {
            let apercus = ou.buttons.matching(NSPredicate(format: "label BEGINSWITH \"Where's?,\" AND value BEGINSWITH 'Widget'")).allElementsBoundByIndex.filter { visible($0) }
            if let large = apercus.max(by: { $0.frame.width < $1.frame.width }) { presser(large); return pause(1.2) }
        }
        point(0.5, 0.74).tap(); pause(1.2)
    }
    private func fermerGalerie() {
        for _ in 0..<2 where toucher(["Close", "Fermer", "close", "fermer"], type: .button, 1, facultatif: true) { pause(0.8) }
    }

    private func ouvrirConversation(_ messages: XCUIApplication) {
        let champ = messages.textFields["messageBodyField"]
        if champ.waitForExistence(timeout: 2) || messages.textViews["messageBodyField"].exists { return }
        let ligne = messages.cells.firstMatch
        if ligne.waitForExistence(timeout: 4) { presser(ligne); pause(1.5); return }
        toucher(["composeButton", "Compose", "Rédiger"], dans: [messages], type: .button, quoi: "pour écrire à un contact fictif du simulateur")
        pause(1); messages.typeText("555-610-6679\n"); pause(1) // un contact d'exemple du simulateur : rien n'est envoyé
    }
}
