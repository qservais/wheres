import SwiftUI
import UIKit

// Les deux couvertures : l'invité voit le titre de la maison et le plan de la ville ; le membre, un bandeau de ville, puis les cafés.

// MARK: L'invité

struct GuestHero: View {
    let edition: HomeEdition
    let note: String?
    let lit: Bool
    let walks: Bool
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    private var big: Bool { type.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            words.padding(.horizontal, T.s4)
            CityPlan(city: edition.city, walks: walks && !big, walker: !big).padding(.top, T.s6 + T.s2) // la tête du grain passe la couture, sans toucher la loupe
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !big {
                kind.frame(maxWidth: 210, minHeight: 52, alignment: .topLeading).padding(.top, 11).padding(.trailing, 102) // les commandes sont à droite, sur 320 aussi
            }
            PosterFit("Trouve ton\nprochain\ncafé préféré.", slams: false).slam(when: lit, em: 60).padding(.top, big ? 72 : T.s2) // en très grand texte, sous les commandes
            if big { stroke(240) } // sous « préféré. », seul sur sa ligne
            else { ViewThatFits(in: .horizontal) { stroke(300); stroke(250) } } // sur 320, un trait de 300 élargirait toute la page
            Text(lede).font(.body).fixedSize(horizontal: false, vertical: true).padding(.top, T.s3).padding(.bottom, T.s4)
            actions
            if big { kind.padding(.top, T.s5) } // le titre et l'action d'abord : au-dessus, ces quatre lignes les chassaient de l'écran
            if let note { HomeNote(text: note).padding(.top, T.s4).transition(.unveil(.top)) }
        }
        .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading)
        .animation(still ? nil : Motion.change, value: note)
    }
    private var kind: some View { Text("Le guide indépendant des cafés de spécialité").font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
    private func stroke(_ width: CGFloat) -> some View { Scribble(.underline, width: width, delay: 0.6, when: lit).padding(.leading, T.s1) }
    private var lede: String {
        edition.total == 0 ? "À \(edition.city) pour commencer." : "À \(edition.city) pour commencer\u{00A0}: \(HomeEdition.cafes(edition.total).replacingOccurrences(of: " ", with: "\u{00A0}")) \(edition.total == 1 ? "choisi" : "choisis")."
    }
    private var actions: some View {
        SideBySide(alignment: .center, gap: 10, stacked: T.s3) {
            HomeMain(title: edition.door("Explorer \(edition.city)"))
            if big {
                Button("Chercher un café") { HomeDoor.search() }.buttonStyle(ActStyle())
            } else {
                Button { HomeDoor.search() } label: { loupe }.buttonStyle(PressStyle()).accessibilityLabel("Chercher un café")
            }
        }
    }
    private var loupe: some View {
        KitIcon(.search, size: 24).dynamicTypeSize(.large).foregroundStyle(T.cobalt)
            .frame(width: T.actionH, height: T.actionH)
            .background(Circle().fill(T.paperHi)).overlay(Circle().strokeBorder(T.cobalt, lineWidth: T.strokeBold))
    }
}

/// La seule action Miel de l'écran.
struct HomeMain: View {
    let title: String
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Button { HomeDoor.catalogue() } label: {
            HStack(spacing: T.s2) { Text(title); if !type.isAccessibilitySize { KitIcon(.chevronRight, size: 20) } } // très grand texte : la place va aux mots
        }
        .buttonStyle(ActStyle(main: true)).accessibilityLabel(title)
    }
}

/// Le plan illustré de la ville, bord à bord, cadré comme à l'écran Ville : le fleuve et chaque nom de quartier entiers. Le grain, lui, sort du cadre :
/// la tête au-dessus de la couture, les pieds sur le pont. Tout le plan mène aux cafés.
private struct CityPlan: View {
    let city: String
    let walks: Bool
    /// En très grand texte, le grain laisse la place aux mots.
    let walker: Bool
    /// Le cadre du grain : son dessin en occupe le milieu, 82 % de la hauteur. Il dépasse la couture de 30 pt, pas plus : au-dessus, il y a la loupe.
    private static let grain: CGFloat = 140, rise: CGFloat = 41

    var body: some View {
        Button { HomeDoor.catalogue() } label: {
            PlanSheet().aspectRatio(PlanSheet.shown.width / PlanSheet.shown.height, contentMode: .fit).frame(maxWidth: .infinity)
                .overlay(alignment: .top) { Rectangle().fill(T.cobalt).frame(height: T.stroke) }
                .contentShape(Rectangle())
        }
        .buttonStyle(PlanPress())
        .accessibilityLabel("Plan illustré de \(city)").accessibilityHint("Affiche tous les cafés")
        .overlay(alignment: .topTrailing) {
            if walker { GrainPlayer(.walk, playing: walks).frame(width: Self.grain).offset(x: T.s2, y: -Self.rise).allowsHitTesting(false) }
        }
    }
}

/// Une si grande image ne se resserre pas sous le doigt : elle s'assombrit à peine.
private struct PlanPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay { T.espresso.opacity(configuration.isPressed ? 0.12 : 0).allowsHitTesting(false) }.animation(Motion.touch, value: configuration.isPressed)
    }
}

/// 14 Mo une fois décodé : préparé hors du fil principal, et rendu quand il est loin.
private struct PlanSheet: View {
    @State private var plan: UIImage?
    @State private var near = false
    /// Déjà déplié une fois : il ne se redéploie pas en revenant.
    @State private var printed = false
    @Environment(\.accessibilityReduceMotion) private var still

    private static let sheet = CGSize(width: 690, height: 559)
    /// Ce qu'on en garde, en points du dessin : sans son cadre à l'ouest, sans la rose des vents à l'est, sans la légende du sud. Aucun nom de quartier
    /// ni repère n'est entamé, à aucune largeur (le même cadrage que l'écran Ville) ; « Guillemins », le plus au sud, garde 25 pt sous lui.
    private static let west: CGFloat = 4, east: CGFloat = 60, south: CGFloat = 512
    static let shown = CGSize(width: sheet.width - west - east, height: south)

    var body: some View {
        GeometryReader { g in
            let k = g.size.width / Self.shown.width // tout le plan dans la largeur : il rétrécit ou grandit avec l'écran, il ne se coupe plus
            ZStack(alignment: .topLeading) {
                T.paperLo
                if let plan {
                    Image(uiImage: plan).resizable().frame(width: Self.sheet.width * k, height: Self.sheet.height * k)
                        .offset(x: -Self.west * k).modifier(Unveil(p: printed || still ? 1 : 0, from: .bottom))
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        .clipped().accessibilityHidden(true)
        .onSight(0) { near = $0 }
        .task(id: near) { await turn(near) }
    }
    private func turn(_ near: Bool) async {
        if near {
            guard plan == nil else { return }
            let ready = await AmeArt.liegeCarte.uiImage?.byPreparingForDisplay()
            guard !Task.isCancelled else { return }
            plan = ready
            guard !printed else { return }
            try? await Task.sleep(nanoseconds: 16_000_000) // une image : il a un départ d'où monter
            withAnimation(still ? nil : Motion.unveil) { printed = true }
        } else {
            do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { return }
            plan = nil
        }
    }
}

// MARK: Le membre

/// Ce que le Passeport permet d'écrire en tête.
enum HomeTally: Equatable {
    case count(Int, of: Int)
    /// Aucun café encore, ou aucune ville commencée.
    case start
    /// Il n'est pas encore venu, ou ne viendra pas (hors ligne) : la ville, et rien d'inventé.
    case bare

    init(_ heard: Heard<Passport>) {
        if let step = heard.value?.active?.progress, step.current > 0, step.target > 0 { self = .count(step.current, of: step.target) }
        else if heard.value != nil { self = .start }
        else { self = .bare }
    }
}

struct MemberHero: View {
    @ObservedObject var passport: PassportModel
    let edition: HomeEdition
    let note: String?
    let lit: Bool
    /// Douze secondes d'attente : une lecture d'avance ratée se tait (PassportModel.load), ici on le dit.
    @State private var silent = false
    @State private var online = AppRouter.shared.dock.online
    /// La note à l'écran. Elle change dans une animation dite (`post`) : le bouton, la une et la suite de la page bougent alors ensemble. Animée
    /// dans la seule couverture, la page sautait d'un coup et laissait un vide sous « Explorer », le temps que la note s'y pose.
    @State private var posted: String?
    @Environment(\.accessibilityReduceMotion) private var still

    init(passport: PassportModel, edition: HomeEdition, note: String?, lit: Bool) {
        self.passport = passport; self.edition = edition; self.note = note; self.lit = lit
        _posted = State(initialValue: Self.says(note, passport.heard, online: AppRouter.shared.dock.online, silent: false))
    }

    /// Une note à la fois : celle de la liste, sinon celle du passeport qui manque ou qui date. Sans réseau ni passeport lu, elle n'attend pas.
    private static func says(_ note: String?, _ heard: Heard<Passport>, online: Bool, silent: Bool) -> String? {
        if !online, heard.value == nil { return (note ?? "Hors ligne.") + " Ton passeport reviendra avec le réseau." }
        return note ?? (heard.late || heard.shown == .failed || heard.shown == .waiting && silent ? "Ton passeport ne répond pas. Tes cafés sont toujours là." : nil)
    }
    private var waiting: Bool { passport.heard.shown == .waiting }
    private var said: String? { Self.says(note, passport.heard, online: online, silent: silent) }
    private func post(_ new: String?) { if still { posted = new } else { withAnimation(Motion.change) { posted = new } } }

    /// Un bandeau, la recherche, le catalogue : trois lignes, et la page est aux cafés. L'objectif, les quartiers et le dernier passage sont au Passeport.
    var body: some View {
        let tally = HomeTally(passport.heard), city = passport.heard.value?.active?.name ?? edition.city, short = ShellView.short
        VStack(alignment: .leading, spacing: 0) {
            MemberBand(tally: tally, city: city, total: edition.total, lit: lit)
            VStack(alignment: .leading, spacing: 0) {
                HomeSearch().padding(.top, -MemberBand.under) // à cheval sur la couture
                if let posted {
                    // La liste gardée : la ligne datée, en Miel, comme au Passeport. Le passeport seul qui manque : le papier et le grain qui patiente.
                    Group { if note != nil { OfflineBanner(text: posted) } else { HomeNote(text: posted) } }
                        .padding(.top, short ? T.s3 : T.s4).transition(.unveil(.top))
                }
                // Sans compte du membre, l'aplat dit déjà combien de cafés a le guide : le bouton ne le répète pas.
                HomeMain(title: edition.door(tally == .bare ? "Explorer \(edition.city)" : edition.all)).padding(.top, short ? T.s3 : T.s4)
            }
            .padding(.horizontal, T.s4)
        }
        .onReceive(AppRouter.shared.dock.$online) { if $0 != online { online = $0 } }
        .onChange(of: said) { post($0) }
        .task(id: waiting) {
            guard waiting else { silent = false; return }
            do { try await Task.sleep(nanoseconds: 12_000_000_000) } catch { return }
            silent = true
        }
    }
}

/// Le bandeau de ville : son nom scotché, et « 12 cafés visités sur 38 » d'un trait. Il monte sous l'heure et tient en deux lignes : c'est une
/// enseigne, pas un tableau. Le toucher ouvre le Passeport, où est le détail.
private struct MemberBand: View {
    let tally: HomeTally
    let city: String
    let total: Int
    let lit: Bool
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .title3) private var words: CGFloat = 21
    /// Ce que l'aplat garde sous la recherche : la moitié du champ.
    static let under = DesignTokens.fieldH / 2
    /// La hauteur du nombre : la ligne la tient d'avance, rien ne saute quand le passeport répond.
    private static let tall: CGFloat = 64
    /// En très grand texte, les mots font 48 : le nombre en fait le double.
    private static let huge: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            TapedTitle(city, tone: .cobalt, tilt: 0, size: .points(24)) // à plat : sur ce premier écran, seuls « À découvrir » et une étiquette penchent
            Button { AppRouter.shared.choose(.passport) } label: {
                line.frame(maxWidth: .infinity, minHeight: type.isAccessibilitySize ? T.tap : Self.tall * 0.76, alignment: .bottomLeading).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityElement(children: .ignore).accessibilityLabel(spoken).accessibilityAddTraits(.isButton).accessibilityHint("Ouvre ton passeport")
        }
        .padding(.horizontal, T.s4).padding(.top, T.s1).padding(.bottom, (ShellView.short ? T.s3 : T.s4) + Self.under)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .topTitle() // l'aplat passé, l'heure retrouve son papier
        .background { T.cobalt.padding(.top, -600) } // tirée vers le bas, la page reste Cobalt
    }

    @ViewBuilder private var line: some View {
        switch tally {
        case .count(let n, let target): count(n, target)
        case .start: phrase("Ton premier tampon\nt’attend au comptoir.")
        case .bare: if total > 0 { phrase("\(HomeEdition.cafes(total))\ndans le guide.") }
        }
    }
    private var spoken: String {
        switch tally {
        case .count(let n, let target): "\(city). \(Self.visited(n)) sur \(target)"
        case .start: "\(city). Ton premier tampon t’attend au comptoir."
        case .bare: total > 0 ? "\(city). \(HomeEdition.cafes(total)) dans le guide." : city
        }
    }
    /// « visités » : au catalogue, « 2 cafés sur 38 » compte des résultats. Ici, on compte des passages.
    static func visited(_ n: Int) -> String { n == 1 ? "1 café visité" : "\(n) cafés visités" }

    /// Deux lignes en Miel, à la place du nombre : un membre sans tampon, ou un passeport pas encore lu.
    private func phrase(_ text: String) -> some View {
        PosterFit(text, tone: .cobalt, cap: words * 1.1, lines: 1...2, ink: T.miel, slams: false).accessibilityRemoveTraits(.isHeader)
    }

    /// Le nombre en Miel, ses mots en Crema sur deux lignes, pied contre pied. Le nombre est un dessin : sa taille ne suit pas celle du texte, les mots si.
    @ViewBuilder private func count(_ n: Int, _ target: Int) -> some View {
        let said = n == 1 ? "café visité" : "cafés visités"
        if type.isAccessibilitySize {
            // Très grand texte : le nombre reste le géant de l'écran, deux fois la hauteur des mots, et les lignes se suivent d'un même pas.
            VStack(alignment: .leading, spacing: T.s3) {
                digits(n, cap: Self.huge)
                PosterFit("\(said) sur \(target)", tone: .cobalt, slams: false, even: true).accessibilityRemoveTraits(.isHeader)
            }
        } else {
            HStack(alignment: .bottom, spacing: T.s3) {
                digits(n).fixedSize()
                PosterFit("\(said)\nsur \(target)", tone: .cobalt, cap: words, lines: 2...2, slams: false).accessibilityRemoveTraits(.isHeader)
            }
            .padding(.trailing, T.s5).frame(maxWidth: .infinity, alignment: .bottomLeading)
            // Le chevron tient à la marge droite, au pied du nombre : entre les mots et le bord, il flottait.
            .overlay(alignment: .bottomTrailing) { KitIcon(.chevronRight, size: 16).foregroundStyle(T.crema).padding(.bottom, T.s1) }
        }
    }
    private func digits(_ n: Int, cap: CGFloat = MemberBand.tall) -> some View {
        PosterFit("\(n)", cap: cap, ink: T.miel, slams: false).dynamicTypeSize(.large).slam(when: lit, em: cap)
    }
}

/// Le dernier passage, en pied de sélection : une ligne de souvenir, pas un bilan. Absent tant que le passeport n'a rien dit.
struct MemberLast: View {
    @ObservedObject var passport: PassportModel
    let store: ExploreStore
    let now: Date
    var body: some View {
        if let last = passport.heard.value?.recent.first {
            LastVisit(visit: last, photo: store.cafes.first { $0.id == last.place.id }?.photo, now: now)
                .padding(.vertical, T.s3)
                .overlay(alignment: .top) { PaperEdge() }.overlay(alignment: .bottom) { PaperEdge() }
                .padding(.horizontal, T.s4).padding(.top, T.s6)
                .frame(maxWidth: 600, alignment: .leading).frame(maxWidth: .infinity)
        }
    }
}

/// Le champ du catalogue, montré d'avance : le toucher y mène.
private struct HomeSearch: View {
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Button { HomeDoor.search() } label: {
            HStack(spacing: T.s2) {
                KitIcon(.search).foregroundStyle(T.cobalt)
                Text(type.isAccessibilitySize ? "Chercher" : "Café, rue, quartier…").font(.body).foregroundStyle(T.muted).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, T.s4).padding(.vertical, T.s1).frame(minHeight: DesignTokens.fieldH)
            .background(Capsule().fill(T.paperHi)).overlay(Capsule().strokeBorder(T.cobalt, lineWidth: T.stroke)).contentShape(Capsule())
        }
        .buttonStyle(PressStyle()).accessibilityLabel("Chercher un café").accessibilityHint("Café, rue ou quartier")
    }
}

private struct LastVisit: View {
    let visit: Passport.Visit
    let photo: Cafe.Photo?
    let now: Date
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .title2) private var name: CGFloat = 23

    var body: some View {
        let place = visit.place, when = HomeWords.last(visit.day, now: now), big = type.isAccessibilitySize
        Button { HomeDoor.cafe(CafeRoute(city: place.city, slug: place.slug)) } label: {
            HStack(spacing: 14) {
                if !big {
                    PrintedPhoto(photo, key: place.slug, width: 320, ratio: 72 / 84, framing: .scissors(for: place.slug)).frame(width: 72).rotationEffect(.degrees(-3))
                }
                VStack(alignment: .leading, spacing: T.s1) {
                    Text(when).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt)
                    PosterFit(place.shortName, cap: name, lines: 1...2, slams: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !big { KitIcon(.chevronRight, size: 16).foregroundStyle(T.cobalt) }
            }
            .frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(CardPress())
        .accessibilityElement(children: .ignore).accessibilityLabel("\(when)\u{00A0}: \(place.shortName)").accessibilityAddTraits(.isButton)
    }
}

enum HomeWords {
    /// « Dernier passage, samedi » dans la semaine ; « Dernier passage, le 12 décembre » au-delà ; le mois d'un souvenir ; rien sans date.
    static func last(_ day: String?, now: Date) -> String {
        let plain = "Dernier passage"
        guard let day, !day.isEmpty else { return plain }
        guard let date = Heure.date(day) else {
            guard let month = Heure.date(day + "-01"), let name = Heure.long(month).split(separator: " ").last else { return plain }
            return "\(plain), \(name) \(day.prefix(4))"
        }
        let calendar = Cafe.calendar
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 99
        switch days {
        case 0: return "\(plain), aujourd’hui"
        case 1: return "\(plain), hier"
        case 2...6: return "\(plain), \(Heure.jours[Heure.weekday(date)])"
        default: return "\(plain), le \(Heure.day(date, now: now))"
        }
    }
}
