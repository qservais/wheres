import SwiftUI

// La une : quatre situations dites par le site (escale, carnet, comme d'hab, magazine) et « À deux pas », tirée du téléphone. La ville, le cadre et la barre
// ne bougent pas quand l'idée change.

/// La ville, chercher, « À visiter », Moi, et un filet.
struct UneHeader: View {
    @ObservedObject var model: AccueilModel
    let tone: Tone
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if type.isAccessibilitySize { // un nom court reste à côté des commandes : sur un petit écran, cette ligne est celle du bouton « Voir le café »
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) { city.dynamicTypeSize(...DynamicTypeSize.accessibility3); Spacer(minLength: 0); icons }
                    VStack(alignment: .leading, spacing: 4) { icons.frame(maxWidth: .infinity, alignment: .trailing); city }
                }
            } else { HStack(spacing: 0) { city; Spacer(minLength: T.s2); icons } }
            Rectangle().fill(tone.ink).frame(height: T.stroke).padding(.top, 2)
        }
        .foregroundStyle(tone.ink).padding(.horizontal, T.s4).padding(.top, T.s1)
        .accessibilityElement(children: .contain).accessibilitySortPriority(2)
    }
    private var city: some View { CityPick(model: model) }
    private var icons: some View {
        HStack(spacing: 2) {
            Button { HomeDoor.search() } label: { KitIcon(.search, size: 26).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }.accessibilityLabel("Chercher un café")
            Button { router.open(.toVisit) } label: { KitIcon(.bookmark, size: 25).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }.accessibilityLabel("À visiter")
            Button { router.open(.me) } label: { MeBadge(signedIn: router.signedIn, initial: router.initial, dock: router.dock, side: 34, disc: tone == .cobalt ? T.miel : T.cobalt, ink: tone == .cobalt ? T.cobalt : T.crema).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
                .accessibilityLabel("Moi").padding(.trailing, -5)
        }
        .buttonStyle(PressStyle()).dynamicTypeSize(.large).fixedSize()
    }
}

/// La ville consultée, à l'Accueil et dans Explorer ; dès qu'il y en a plusieurs, elle se change ici.
struct CityPick: View {
    @ObservedObject var model: AccueilModel
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        if model.many {
            Button { AppRouter.shared.show(.cities) } label: { HStack(spacing: T.s2) { name; KitIcon(.chevronDown, size: 20) }.frame(minHeight: T.tap).contentShape(Rectangle()) }
                .buttonStyle(PressStyle()).accessibilityLabel(model.name).accessibilityHint("Change de ville")
        } else { name.frame(minHeight: T.tap) }
    }
    private var name: some View {
        Text(model.name.poster).font(.custom("BowlbyOne-Regular", size: 22, relativeTo: .title2)).lineLimit(type.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.6)
            .accessibilityLabel(model.name).accessibilityAddTraits(.isHeader)
    }
}

struct UneView: View {
    @ObservedObject var model: AccueilModel
    @ObservedObject var store: ExploreStore
    /// La une de cet instant, choisie par la page.
    let front: Une
    let now: Date
    let lit: Bool
    let active: Bool
    /// La hauteur de l'en-tête et de son bandeau : la photo se règle sur ce qui reste jusqu'à la barre.
    let from: CGFloat
    let calm: CGFloat
    /// Du bas de la une au premier mot du bloc suivant.
    let tail: CGFloat
    /// Une envie choisie page descendue : la une revient en haut.
    let up: () -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.firstScreen) private var screen
    @Environment(\.dockApart) private var apart
    /// VoiceOver : le bouton touché s'efface avec l'idée, la lecture reprend au titre de la nouvelle une.
    @AccessibilityFocusState private var titled: Bool
    /// Le ticket est entier à l'écran : l'intro peut le relever.
    @State private var printed = false
    /// Une autre envie a été choisie ici : le nouveau grain joue son geste tout de suite.
    @State private var changed = false
    /// Combien de unes se sont suivies : celle d'avant reste au-dessus, et se déchire.
    @State private var turns = 0
    private var big: Bool { type.isAccessibilitySize }
    private var short: Bool { ShellView.short }
    /// Très grand texte : la barre a sa bande, rien ne passe dessous.
    private func column<C: View>(@ViewBuilder _ rows: () -> C) -> some View { UneColumn(from: from, calm: calm, screen: apart ? FirstScreen() : screen, tail: tail) { rows() } }

    var body: some View {
        ZStack(alignment: .topLeading) { // d'une une à l'autre, l'ancienne se déchire vers le haut : jamais deux textes l'un dans l'autre
            switch front {
            case .magazine(let cover): magazine(cover).background(T.crema).transition(turn).zIndex(-Double(turns))
            case .escale: escale.background(T.crema).transition(turn).zIndex(-Double(turns))
            case .carnet(let stamp): carnet(stamp).background(T.crema).transition(turn).zIndex(-Double(turns))
            case .idea(let idea): dhab(idea).background(T.crema).transition(turn).zIndex(-Double(turns))
            case .close(let cafe, let near): close(cafe, near).background(T.crema).transition(turn).zIndex(-Double(turns))
            case .empty: waiting.background(T.crema).transition(turn).zIndex(-Double(turns))
            }
        }
        .foregroundStyle(T.cobalt)
        .onChange(of: front.kind) { _ in turns += 1 }
        .task(id: seen) { if seen != nil { model.shown() } }
    }

    private var turn: AnyTransition { still ? .identity : .dechire }

    /// Le jour de la suggestion réellement à l'écran : l'onglet est devant, et la une est la sienne.
    private var seen: String? { if active, model.sure, case .idea = front { model.mine?.day } else { nil } }

    // MARK: Magazine

    private func magazine(_ cover: Accueil.Cover) -> some View {
        column {
            if model.masks(on: now), !big { undo.padding(.horizontal, T.s4).padding(.top, T.s2) }
            VStack(spacing: 7) {
                // L'encre occupe 698,6 des 720 de large du dessin : agrandi d'autant, il touche les deux bords des filets. Ses proportions ne changent pas.
                Color.clear.aspectRatio(698.6 / 96, contentMode: .fit).overlay { AmeArt.enseigne.image.resizable().scaledToFill().scaleEffect(720 / 698.6) }.frame(maxWidth: .infinity).accessibilityElement().accessibilityLabel("Where’s Coffee ?").accessibilityAddTraits(.isHeader).accessibilityFocused($titled)
                VStack(spacing: 6) {
                    Rectangle().fill(T.cobalt).frame(height: T.stroke)
                    if !big { // un ornement : en très grand texte, la place va au café
                        SideBySide(alignment: .firstTextBaseline) {
                            Surtitre(text: "Le guide des cafés indépendants").minimumScaleFactor(0.7).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            Text("N° \(String(format: "%02d", model.edition?.issue ?? Parution.issue(now, in: model.calendar)))").font(.footnote.weight(.bold)).tracking(1.2).fixedSize().accessibilityLabel("Numéro \(model.edition?.issue ?? Parution.issue(now, in: model.calendar))")
                        }
                        Rectangle().fill(T.cobalt).frame(height: T.stroke)
                    }
                }
            }
            .padding(.horizontal, T.s4).padding(.top, model.masks(on: now) && !big ? T.s2 : T.s4)
            if let cafe = store.cafes.first(where: { $0.id == cover.cafe }) {
                if big { // très grand texte : le nom et le bouton d'abord, entiers dès l'ouverture, bandeau « Pas de réseau » compris ; la photo ensuite
                    cafeName(cafe.shortName, cap: 34).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, T.s4).padding(.top, T.s5).accessibilityHidden(true).part(.command)
                    see(cafe).accessibilityLabel("Voir le café, \(cafe.shortName)")
                }
                CafeDoor(cafe: cafe, status: cafe.status(at: now)) {
                    VStack(alignment: .leading, spacing: T.s2) {
                        UnePhoto(cafe: cafe, ratio: big ? 1.5 : short ? 1.42 : 1.04, widest: big ? nil : 1.95, tilt: -1.2, front: true)
                            .overlay(alignment: .topLeading) { Etiquette(text: "À la une").introLast().offset(x: 18, y: -9) }
                            .overlay(alignment: .bottomLeading) { if !big { name(cafe).padding(.trailing, short ? 108 : 124).offset(x: 4, y: 6).introGlue() } }
                            .overlay(alignment: .bottomTrailing) { if !big { UneGrain(.photo, side: short ? 124 : 152).offset(x: 8, y: 20) } }
                            .padding(.horizontal, 14).padding(.top, T.s2)
                        facts(cafe, angle: cover.angle).fixedSize(horizontal: false, vertical: true).padding(.horizontal, T.s4).padding(.top, T.s3)
                    }
                }
                .accessibilityValue(store.distance(to: cafe) ?? cover.angle ?? "")
                .padding(.top, T.s3).part(.photo)
                if !big { see(cafe) }
            }
            doors.padding(.top, T.s3).part(.command)
            if model.masks(on: now), big { undo.padding(.horizontal, T.s4).padding(.top, T.s3).part(.command) } // en très grand texte, elle prendrait la place de la une
        }
    }
    private func see(_ cafe: Cafe) -> some View { UneMain(title: "Voir le café") { HomeDoor.cafe(cafe.route) }.padding(.horizontal, T.s4).padding(.top, T.s3).part(.command) }
    /// La suggestion est masquée : le dire, et pouvoir revenir dessus toute la journée, comme sur le site.
    private var undo: some View {
        SideBySide(alignment: .center) {
            Text("«\u{00A0}Comme d’hab\u{00A0}?\u{00A0}» revient demain.").font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Button { move { model.unhide() }; titled = true } label: { Text("La revoir").font(.subheadline.weight(.bold)).underline().frame(minWidth: T.tap, minHeight: T.tap).contentShape(Rectangle()) }.buttonStyle(PressStyle()).accessibilityHint("Remet la suggestion")
        }
    }
    /// La mesure du site : la ligne la plus longue tient dans 66 % de la photo, sur deux lignes au plus, à toutes les largeurs.
    private func name(_ cafe: Cafe) -> some View {
        let rows = cafe.shortName.count > 12 ? SelectionBlock.cut(cafe.shortName) : [cafe.shortName], wide = min(UIScreen.main.bounds.width, 600) - 2 * T.s4
        return NameTag(rows.joined(separator: "\n"), size: min(38, max(18, wide * 0.65 / (CGFloat(rows.map(\.count).max() ?? 1) * 0.76 + 1.4))), foot: 8)
            .overlay(alignment: .bottomLeading) { Scribble(.underline, width: 128, delay: 0.6, when: lit).offset(x: 18, y: -6) }
            .rotationEffect(.degrees(-2.5))
    }

    /// L'état, puis la distance si on la connaît, sinon ce que la fiche dit de sûr.
    private func facts(_ cafe: Cafe, angle: String? = nil) -> some View {
        let more = store.distance(to: cafe) ?? angle
        return ViewThatFits(in: .horizontal) { // la suite tient sur la ligne, ou passe entière dessous
            HStack(alignment: .firstTextBaseline, spacing: 5) { OpenLine(status: cafe.status(at: now), font: .body, whole: true, mark: false); if let more { Text("· \(more)").font(more == angle ? .body : .body.weight(.bold)).lineLimit(1) } }.fixedSize()
            VStack(alignment: .leading, spacing: 2) { OpenLine(status: cafe.status(at: now), font: .body, whole: true, mark: false); if let more { Text(more).font(more == angle ? .body : .body.weight(.bold)).fixedSize(horizontal: false, vertical: true) } }
        }
    }

    /// « Autour de moi | Explorer Liège → »
    private var doors: some View {
        SideBySide(alignment: .center, gap: 0) {
            around.fixedSize(horizontal: !big, vertical: false)
            if !big { Rectangle().fill(T.cobalt).frame(width: T.stroke, height: 20).padding(.horizontal, T.s4) }
            // Un nom trop long ne se coupe pas : la ville est déjà dite en haut de la page.
            if big { explore("Explorer \(model.name)") } else { ViewThatFits(in: .horizontal) { explore("Explorer \(model.name)").lineLimit(1); explore("Explorer").accessibilityLabel("Explorer \(model.name)") } }
        }
        .padding(.horizontal, T.s4)
    }
    private func explore(_ title: String) -> some View { UneLink(title: title, spread: true) { HomeDoor.catalogue() } }
    private var around: some View {
        Button { Task { await model.around() } } label: {
            HStack(spacing: T.s2) { if model.searching { GrainTurn(side: 22) } else { KitIcon(.locate, size: 22) }; Text("Autour de moi").font(.body.weight(.bold)) }
                .frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).disabled(model.searching).grainAside()
    }

    // MARK: Comme d'hab, un peu différent, surprends-moi, à deux pas

    private func dhab(_ idea: Une.Idea) -> some View {
        column {
            cobalt(idea.mood == .usual ? ["Comme", "d’hab ?"] : idea.mood == .different ? ["On", "change ?"] : ["Cap sur", "ailleurs"],
                   kicker: big ? nil : model.mine?.firstName.map { "Bonjour \($0)" } ?? "Bonjour", grain: idea.mood == .usual ? .latte : idea.mood == .different ? .walk : .orient, cafe: idea.cafe, reason: idea.line, room: idea.lines) { model.tell("touche") }
            SideBySide(alignment: .center, gap: T.s3, stacked: T.s3) {
                ForEach(idea.others.indices, id: \.self) { n in // les pilules restent en place, seul leur mot change
                    let mood = idea.others[n], said = mood == .usual ? "Comme d’hab" : mood == .different ? "Un peu différent" : "Surprends-moi"
                    Button { changed = true; move { model.change(mood) }; up(); titled = true } label: { Text(said).animation(nil, value: said) }
                        .buttonStyle(UneAct(main: false, quiet: true))
                }
            }
            .padding(.horizontal, T.s4).padding(.top, short ? T.s3 : T.s4).part(.command)
            doors.padding(.top, T.s1).part(short ? .minor : .command) // petit écran : la photo ne se réduit pas à une fente pour elles
            options.part(.minor)
        }
        .task(id: idea.photos) {
            for url in idea.photos { _ = await RemoteImage.load(url) }
        } // prêtes d'avance : l'aller se découvre comme le retour
    }
    /// Se passer de la suggestion : aujourd'hui seulement, ou pour de bon dans les réglages.
    private var options: some View {
        SideBySide(alignment: .center, gap: T.s3, stacked: T.s2) {
            small("Masquer pour aujourd’hui") { Haptic.choice(); move { model.hide() }; titled = true }
            if !big { Spacer(minLength: 0) }
            small("Régler les suggestions") { AppRouter.shared.open(.settings) }
        }
        .padding(.horizontal, T.s4)
    }
    private func small(_ title: String, act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(title).font(.footnote.weight(.semibold)).underline().multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(minHeight: T.tap).contentShape(Rectangle()) }
            .buttonStyle(PressStyle()).grainAside()
    }
    private func close(_ cafe: Cafe, _ near: AccueilModel.Close) -> some View {
        column {
            cobalt(["À deux", "pas"], kicker: "Autour de toi", grain: .lookout, cafe: cafe, reason: near.bon ? "Tu as un bon à y utiliser." : "Tu l’avais gardé dans «\u{00A0}À visiter\u{00A0}».", meters: near.meters)
            SideBySide(alignment: .center, gap: T.s3, stacked: T.s3) {
                if near.bon { Button("Voir mes bons") { AppRouter.shared.nav.push(.shop(.bons)) }.buttonStyle(UneAct(main: false, quiet: true)) }
                Button("Revenir à la une") { move { model.back() } }.buttonStyle(UneAct(main: false, quiet: true))
            }
            .padding(.horizontal, T.s4).padding(.top, T.s4).part(.command)
        }
    }
    /// Deux pièces de la colonne : le titre, puis le café.
    @ViewBuilder private func cobalt(_ title: [String], kicker: String?, grain: GrainMove, cafe: Cafe, reason: String, room: [String] = [], meters: Double? = nil, opened: @escaping () -> Void = {}) -> some View {
            ZStack {
                UneTitle(spoken: title.joined(separator: " "), lines: [.init(text: title[0], ink: T.crema, cap: 46), .init(text: title[1], ink: T.miel, cap: 46)], kicker: kicker, tone: .cobalt, air: short ? 6 : 14, step: short ? 9 : 15) { UneGrain(grain, side: short ? 112 : 124, now: changed && !still) }
                    .accessibilityFocused($titled).id(title).transition(.identity)
            }
            .animation(nil, value: title)
            .padding(.horizontal, T.s4).padding(.top, short && !big ? T.s2 : T.s4).padding(.bottom, short ? T.s3 : T.s4).frame(maxWidth: .infinity, alignment: .leading).background(T.cobalt)
            CafeDoor(cafe: cafe, status: cafe.status(at: now), opened: opened) {
                VStack(alignment: .leading, spacing: short ? T.s2 : T.s5) {
                    if !big { photo(cafe) }
                    VStack(alignment: .leading, spacing: short ? 5 : 10) {
                        SideBySide(alignment: .center, gap: T.s4, stacked: T.s4) {
                            ZStack(alignment: .leading) { cafeName(cafe.shortName, cap: 34).frame(maxWidth: .infinity, alignment: .leading).background(T.crema).id(cafe.id).transition(.identity) }.animation(nil, value: cafe.id)
                            if !big { UnePill(title: "Voir le café") }
                        }
                        if big { UnePill(title: "Voir le café", wide: true).padding(.vertical, T.s2) } // avant la phrase : entière au-dessus de la barre
                        ZStack(alignment: .topLeading) { // la place de la phrase la plus longue, sous l'horaire : les boutons ne bougent pas quand l'idée change
                            if !big { ForEach(room, id: \.self) { said($0, cafe, meters).hidden() } }
                            said(reason, cafe, meters).background(T.crema).id(cafe.id).transition(.identity)
                        }
                        .animation(nil, value: cafe.id) // les mots changent ensemble, d'un coup ; seule la photo se découvre
                    }
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, T.s4).padding(.top, big ? T.s5 : short ? T.s2 : 0)
                    if big { photo(cafe) } // le nom et le bouton d'abord, entiers dès l'ouverture
                }
            }
            .accessibilityValue([reason, meters.map(Cafes.label) ?? store.distance(to: cafe)].compactMap { $0 }.joined(separator: " ")).accessibilityInputLabels(["Voir le café", cafe.shortName])
            .part(.photo)
    }
    private func photo(_ cafe: Cafe) -> some View {
        UnePhoto(cafe: cafe, ratio: big ? 2.1 : 1.25, widest: big ? nil : short ? 2.5 : 2.2, tilt: -1.6, front: true) // haute, elle rend sa place aux commandes (UneColumn)
            .overlay(alignment: .topLeading) { Scotch(width: 78, tilt: -9).offset(x: 18, y: -5).introGlue() }
            .overlay(alignment: .bottomTrailing) { Scotch(width: 64, tilt: -9).offset(x: -16, y: 5).introGlue() }
            .padding(.horizontal, 14).background { if !big { VStack(spacing: 0) { T.cobalt.topTitle(); T.crema } } }
    }
    /// Pourquoi lui, puis l'horaire et la distance.
    private func said(_ reason: String, _ cafe: Cafe, _ meters: Double?) -> some View {
        VStack(alignment: .leading, spacing: short ? 5 : 10) {
            Text(reason).font(.body).foregroundStyle(T.espresso).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            SideBySide(alignment: .firstTextBaseline, gap: 5) {
                OpenLine(status: cafe.status(at: now), font: .body, whole: true)
                if let far = meters.map(Cafes.label) ?? store.distance(to: cafe) { Text(big ? far : "· \(far)").font(.body.weight(.bold)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// Un nom court tient sur une ligne ; un long se coupe en deux lignes équilibrées, d'une seule taille : « Le » ne reste jamais seul.
    private func cafeName(_ name: String, cap: CGFloat) -> some View { UnePoster(name, cap: cap, lines: name.count <= 12 ? 1...1 : 1...2, roof: false, same: name.count > 12) }
    private func text(_ title: String, act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(title).font(.body.weight(.bold)).foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap).contentShape(Rectangle()) }.buttonStyle(PressStyle()).grainAside()
    }
    private func move(_ change: () -> Void) { still ? change() : withAnimation(Motion.change, change) }

    // MARK: Escale

    @ViewBuilder private var escale: some View {
        if model.city == "liege" { liege } else { elsewhere } // Liège est la seule ville dont le plan est dessiné dans l'app
    }
    private var tally: String {
        guard let p = model.mine?.progress, p.visited > 0 else { return HomeEdition.cafes(store.cafes.count) }
        return "\(HomeEdition.cafes(p.visited)) sur \(p.total)"
    }
    private var liege: some View {
        column {
            UneTitle(spoken: "Escale à \(model.name)", lines: [.init(text: "Escale à", cap: short ? 38 : 43), .init(text: model.name, cap: 56)], underline: true, lit: lit) { Color.clear.frame(width: short ? 124 : 160, height: 1) }
                .overlay(alignment: .topTrailing) { if !big { TirageUne(tilt: 6, border: 7, perforated: true) { Timbre(path: model.ville?.stamp).frame(width: short ? 122 : 172) }.offset(x: short ? 6 : 2, y: short ? 26 : 34) } }
                .padding(.horizontal, T.s4).padding(.top, T.s3).zIndex(2)
            Retrait(least: big ? 1 : 0.68) { TirageUne(tilt: -0.8) { PlanSheet().aspectRatio(PlanSheet.shown.width / PlanSheet.shown.height, contentMode: .fit).overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: T.stroke) } }.introSheet(tilt: big ? 0 : -0.8, border: 6) }
                .accessibilityElement(children: .ignore).accessibilityLabel("Plan illustré de \(model.name). \(tally)")
                .overlay(alignment: .bottomLeading) { Etiquette(text: tally, fill: T.praline, ink: T.encrePraline, size: 19, tilt: -3, air: 6).offset(x: 2, y: 28).introGlue().accessibilityHidden(true) }
                .overlay(alignment: .bottomTrailing) { if !big { UneGrain(.orient, side: short ? 92 : 128).offset(x: short ? 22 : 6, y: short ? 30 : 26) } }
                .padding(.horizontal, short ? 32 : 14).padding(.top, T.s4).zIndex(1).part(.photo)
            UneMain(title: "Explorer \(model.name)") { HomeDoor.catalogue() }.padding(.horizontal, T.s4).padding(.top, T.s4 + T.s5).part(.command)
            firstStop
            doorAround.padding(.top, T.s2).part(.command)
        }
    }
    /// Une première adresse, sous le bouton : un bon ou une adresse gardée tout près, sinon la une de la ville.
    @ViewBuilder private var firstStop: some View {
        let near = model.near(store, now: now), cover = near == nil ? Une.cover(model, store, now: now) : nil
        if let cafe = near?.cafe ?? cover?.cafe {
            let why = near.map { $0.close.bon ? "Un bon à utiliser" : "À visiter" } ?? cover?.angle ?? "", when = cafe.status(at: now).line + (near.map { " · \(Cafes.label(meters: $0.close.meters))" } ?? "")
            let line = [why, when].filter { !$0.isEmpty }.joined(separator: " · ")
            VStack(alignment: .leading, spacing: 0) { // l'intertitre et son adresse, ensemble au-dessus de la barre ou dessous
            HStack(spacing: T.s3) { UnePoster(near == nil ? "Premier arrêt" : "À deux pas", cap: 24, lines: 1...1).frame(maxWidth: near == nil ? 214 : 172, alignment: .leading); Rectangle().fill(T.cobalt).frame(height: T.stroke) }.padding(.horizontal, T.s4).padding(.vertical, T.s4)
            CafeDoor(cafe: cafe, status: cafe.status(at: now)) {
                HStack(spacing: T.s4) {
                    if !big, cafe.photo != nil { TirageUne(tilt: -2, border: 0) { PrintedPhoto(cafe.photo, key: cafe.slug, width: 320, ratio: 1.35).withCup().frame(width: 84) }.overlay(alignment: .top) { Scotch(width: 40, tilt: -2).offset(y: -5) } }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(cafe.shortName).font(.title3.weight(.bold))
                        VStack(alignment: .leading, spacing: 2) { // le motif, puis l'horaire : jamais « Fermé · » seul en bout de ligne
                            ForEach(big ? line.replacingOccurrences(of: "\u{00A0}· ", with: " · ").components(separatedBy: " · ") : [why, when].filter { !$0.isEmpty }, id: \.self) { Text($0) }
                        }
                        .font(.subheadline).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0); KitIcon(.chevronRight, size: 22)
                }
                .padding(.horizontal, T.s4).contentShape(Rectangle())
            }
            .accessibilityValue(line).grainAside()
            }
            .part(.command)
        }
    }
    private var elsewhere: some View {
        column {
            UneTitle(spoken: "Escale à \(model.name)", lines: [.init(text: "Escale à\n\(model.name)", cap: 48)], kicker: model.ville?.countryName, kickerSmall: true, underline: true, lit: lit) { UneGrain(.walk, side: 96) }.padding(.horizontal, T.s4).padding(.top, T.s4) // un nom long rapetisse, il ne se coupe pas
            // Une ville sans timbre porte le visa de la maison, comme sur le site : jamais un papier vide.
            Retrait(least: big ? 1 : model.ville?.stamp == nil ? 0.68 : 0.88) { // un timbre large garde sa taille : c'est « Mes villes » qui passe dessous
                TirageUne(tilt: -2, border: 12, perforated: true) { if let stamp = model.ville?.stamp { Timbre(path: stamp).frame(maxWidth: .infinity) } else { Image(decorative: "Visa-city-generic").resizable().scaledToFit() } }.introSheet(tilt: big ? 0 : -2, arrived: printed)
                    .task { // la carte de la ville est là : l'intro imprime celle-ci, jamais un papier vide
                        guard IntroMarks.shared.bare else { return }
                        _ = await Timbre.image(model.ville?.stamp)
                        try? await Task.sleep(nanoseconds: 34_000_000) // dessinée
                        printed = true
                    }
                    .overlay(alignment: .top) { Scotch(width: 96, tilt: 1).offset(y: -12).introGlue() }
            }
            .frame(maxWidth: (screen.room + screen.below) * 0.46 * (model.ville?.stamp == nil ? 1 : 1.34)).frame(maxWidth: .infinity) // les mesures du site
            .padding(.horizontal, 14).padding(.top, T.s4 + T.s2).padding(.bottom, T.s2).part(.photo)
            if Une.cover(model, store, now: now) == nil {
                VStack(alignment: .leading, spacing: T.s2) {
                    UnePoster("Premier arrêt", cap: 27, lines: 1...1)
                    Text("Une première adresse pour ton carnet.").font(.body).foregroundStyle(T.espresso).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, T.s4).padding(.top, T.s4)
            }
            UneMain(title: "Explorer \(model.name)") { HomeDoor.catalogue() }.padding(.horizontal, T.s4).padding(.top, T.s4).part(.command)
            firstStop
            text("Mes villes") { AppRouter.shared.show(.cities) }.padding(.top, T.s4).part(.minor)
        }
    }
    private var doorAround: some View { around.padding(.horizontal, T.s4) }

    // MARK: Dans ton carnet

    private var wonSide: CGFloat { short && !big ? 100 : 116 }
    private func carnet(_ stamp: Accueil.Stamp) -> some View {
        let route = CafeRoute(city: model.city, slug: stamp.cafe.slug)
        let tight = short && !big && stamp.cafe.name.count > 12 // un nom sur deux lignes poussait « Revoir ma visite » sous la barre du petit iPhone
        return column {
            VStack(alignment: .leading, spacing: big ? T.s6 : short ? T.s2 : T.s4) {
            UneTitle(spoken: "Dans ton carnet", lines: [.init(text: "Dans ton", cap: 38), .init(text: "carnet", cap: 46)], underline: true, lit: lit) { UneGrain(.celebrate, side: short ? 108 : 128) }.padding(.horizontal, T.s4)
            VStack(alignment: .leading, spacing: big ? T.s5 : T.s3) {
                CachetComptoir(air: short ? 14 : 18) {
                    VStack(alignment: .leading, spacing: short ? T.s2 : T.s3) {
                        VStack(spacing: T.s2) {
                            SideBySide(alignment: .firstTextBaseline) { Surtitre(text: "Visite confirmée").frame(maxWidth: .infinity, alignment: .leading); Text(Heure.minutes(stamp.time).map(Heure.label) ?? stamp.time).font(.subheadline.weight(.bold)) }
                            Rectangle().fill(T.cobalt).frame(height: T.stroke)
                        }
                        cafeName(stamp.cafe.name, cap: tight ? 26 : 36).modifier(EncreUsee())
                        Text([stamp.cafe.quartier.map(QuartierNom.colle), model.name].compactMap { $0 }.joined(separator: " · ")).font(.body).fixedSize(horizontal: false, vertical: true)
                    }
                }
                SideBySide(alignment: .center) {
                    VStack(alignment: .leading, spacing: T.s1) {
                        if let p = stamp.progress {
                            UnePoster("\(p.visited) sur \(p.total)", cap: 28, lines: 1...1)
                            Text("\(p.visited == 1 ? "café visité" : "cafés visités") à \(model.name)").font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        }
                        if !short || big { Text(stamp.first ? "Premier passage chez \(stamp.cafe.name)." : "\(stamp.count)e passage chez \(stamp.cafe.name).").font(.subheadline).foregroundStyle(T.espresso).fixedSize(horizontal: false, vertical: true).padding(.top, T.s3) } // petit écran : le bouton du passeport tient au premier regard
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let won = stamp.stickers.first { StickerView(art: won.art, id: won.name, side: wonSide, label: "Sticker gagné : \(won.name)") } else if let stamp = model.ville?.stamp { TirageUne(tilt: 4, border: 6, perforated: true) { Timbre(path: stamp) }.frame(width: tight ? 92 : 124) } // jamais un sticker qu'on n'a pas
                }
                .padding(.horizontal, 6).padding(.top, short ? 0 : T.s3)
            }
            .padding(12).padding(.vertical, short ? 0 : T.s1).background(T.paperHi).rotationEffect(.degrees(big ? 0 : -1)).introSheet(tilt: big ? 0 : -1, arrived: printed, own: true).padding(.horizontal, 14)
            .task { // le ticket est entier, son image comprise : l'intro peut relever cette page, telle quelle
                guard IntroMarks.shared.bare else { return }
                if let won = stamp.stickers.first { _ = await StickerPress.cut(won.art, side: StickerGauge(won.art, wonSide).side) } else { _ = await Timbre.image(model.ville?.stamp) }
                try? await Task.sleep(nanoseconds: 34_000_000) // dessinée
                printed = true
            }
            }
            .padding(.top, short ? T.s2 : T.s4)
            UneMain(title: "Ouvrir mon passeport") { AppRouter.shared.choose(.passport) }.padding(.horizontal, T.s4).padding(.top, big ? T.s6 : short ? T.s4 : T.s4 + T.s3).part(.command)
            text("Revoir ma visite") { HomeDoor.cafe(route) }.padding(.top, short ? 0 : T.s2).part(.command)
        }
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            if store.phase == .failed {
                StateMessage(title: "La liste n’a pas pu être chargée", text: Trouble.now.text, pose: Trouble.now.pose) { RetryButton { Task { await store.refresh(); await model.refresh() } } }
            } else if store.phase == .ready {
                StateMessage(title: "Rien à la une pour le moment", text: "Les cafés de \(model.name) sont dans Explorer.", pose: .lookout) { Button("Explorer") { HomeDoor.catalogue() }.buttonStyle(ActStyle(main: true)) }
            } else { EmptySlot(.rect).aspectRatio(1.04, contentMode: .fit).padding(.horizontal, 14).accessibilityElement(children: .ignore).accessibilityLabel("Chargement des cafés") }
        }
        .padding(.top, T.s5)
    }
}

/// Le timbre « Coffee Post » d'une ville. Celui de Liège est dans l'app : il est là sans réseau.
struct Timbre: View {
    let path: String?
    /// Avec son adresse : le timbre d'une ville ne reste pas sous le nom de la suivante.
    @State private var loaded: (path: String?, image: UIImage?)
    private static let liege = "/brand/city-stamps/png/liege.png"
    static func image(_ path: String?) async -> UIImage? {
        if path == liege { return UIImage(named: "TimbreLiege") }
        guard let url = Site.media(path) else { return nil }
        return await RemoteImage.load(url)
    }
    init(path: String?) { self.path = path; _loaded = State(initialValue: (path, nil)) }
    var body: some View {
        ZStack {
            T.paperHi // les dents du timbre sont découpées dans le dessin : dessous, le blanc du cadre
            if let image = path == Self.liege ? UIImage(named: "TimbreLiege") : loaded.path == path ? loaded.image : nil { Image(uiImage: image).resizable().transition(.identity) }
        }
        .aspectRatio(800 / 571, contentMode: .fit).accessibilityHidden(true)
        .task(id: path) { let image = await Self.image(path); if !Task.isCancelled { loaded = (path, image) } }
    }
}

/// Ce que la une montre. Choisi ici une fois par rendu : le site dit la situation, la liste des cafés dit ce qui peut se montrer.
@MainActor enum Une {
    struct Idea { let mood: AccueilModel.Mood, cafe: Cafe, line: String, lines: [String], others: [AccueilModel.Mood], photos: [URL] }
    case magazine(Accueil.Cover), escale, carnet(Accueil.Stamp), idea(Idea), close(Cafe, AccueilModel.Close), empty

    var kind: Int { switch self { case .magazine: 0; case .escale: 1; case .carnet: 2; case .idea: 3; case .close: 4; case .empty: 5 } }
    /// « À deux pas » s'y montre : en une, ou à la ligne de l'escale.
    var nearby: Bool { switch self { case .close, .escale: true; default: false } }
    var tone: Tone { switch self { case .idea, .close: .cobalt; default: .crema } }

    static func pick(_ model: AccueilModel, _ store: ExploreStore, now: Date) -> Une {
        let mine = model.mine(on: now) // hier : ses habitudes ne disent rien d'aujourd'hui
        let near = model.near(store, now: now)
        let by = { (id: String?) in id.flatMap { id in store.cafes.first { $0.id == id } } }
        switch Accueil.front(escale: model.escale, near: near != nil, mine: mine, now: now, known: { by($0) != nil }) {
        case .escale: return .escale
        case nil: if let near { return .close(near.cafe, near.close) }
        case .carnet: if let stamp = mine?.stamp { return .carnet(stamp) }
        case .dhab where !model.hidden:
            if let s = mine?.suggestion, let usual = by(s.usual.cafe) {
                let different = by(s.different?.cafe), surprise = by(s.surprise?.cafe)
                let has: [AccueilModel.Mood] = [.usual] + (different == nil ? [] : [.different]) + (surprise == nil ? [] : [.surprise]), mood = has.contains(model.mood) ? model.mood : .usual
                let dot = { (said: String) in said.last?.isLetter == true ? said + "." : said } // les raisons du site viennent sans point
                let lines = [dot(s.usual.line ?? s.usual.reason)] + (different == nil ? [] : [dot(s.different!.reason)]) + (surprise == nil ? [] : [dot(s.surprise!.reason)])
                let line = lines[has.firstIndex(of: mood)!]
                return .idea(Idea(mood: mood, cafe: mood == .usual ? usual : mood == .different ? different! : surprise!, line: line, lines: lines, others: has.filter { $0 != mood }, photos: [usual, different, surprise].compactMap { $0?.photo?.sizes(1080) }.compactMap(\.url)))
            }
        default: break
        }
        return cover(model, store, now: now).map { .magazine(.init(cafe: $0.cafe.id, angle: $0.angle)) } ?? .empty
    }
    /// L'adresse à la une de la ville, avec ce qu'on en dit.
    static func cover(_ model: AccueilModel, _ store: ExploreStore, now: Date) -> (cafe: Cafe, angle: String)? {
        let covers = [model.mine(on: now)?.cover].compactMap { $0 } + (model.edition?.covers ?? [])
        let of = { (list: [Accueil.Cover]) -> (cafe: Cafe, angle: String)? in
            for c in list { if let cafe = store.cafes.first(where: { $0.id == c.cafe }) { return (cafe, c.angle) } }
            return nil
        }
        return of(covers) ?? (store.cafes.isEmpty ? nil : of(Accueil.fallback(store.cafes, now: now).covers))
    }
}
