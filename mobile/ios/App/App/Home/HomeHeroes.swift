import SwiftUI
import UIKit

// Les deux couvertures : l'invité voit le titre de la maison et le plan de la ville ; le membre, où il en est.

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
            CityPlan(city: edition.city, walks: walks && !big, walker: !big).padding(.top, big ? T.s5 : 74) // la place du grain, debout sur la couture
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

/// Le plan illustré de la ville, bord à bord, et le grain qui en sort. Tout le plan mène aux cafés.
private struct CityPlan: View {
    let city: String
    let walks: Bool
    /// En très grand texte, le grain laisse la place aux mots.
    let walker: Bool
    /// La coupe du haut passe sous les deux repères de Hors-Château : aucun n'est entamé.
    private static let window: CGFloat = 452

    var body: some View {
        Button { HomeDoor.catalogue() } label: {
            PlanSheet().frame(height: Self.window).frame(maxWidth: .infinity)
                .overlay(alignment: .top) { Rectangle().fill(T.cobalt).frame(height: T.stroke) }
                .contentShape(Rectangle())
        }
        .buttonStyle(PlanPress())
        .accessibilityLabel("Plan illustré de \(city)").accessibilityHint("Affiche tous les cafés")
        .overlay(alignment: .topLeading) {
            if walker { GrainPlayer(.walk, playing: walks).frame(width: 196).offset(x: -2, y: -54) }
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

    var body: some View {
        GeometryReader { g in
            let k = max(1, (g.size.width + 28) / Self.sheet.width) // un écran plus large que le plan : il s'agrandit
            let low = min(0, g.size.height - Self.sheet.height * k) // calé en bas : le Centre et la Meuse, sans coupe au pied
            ZStack(alignment: .topLeading) {
                T.paperLo
                if let plan {
                    Image(uiImage: plan).resizable().frame(width: Self.sheet.width * k, height: Self.sheet.height * k)
                        .offset(x: -14, y: low).modifier(Unveil(p: printed || still ? 1 : 0, from: .bottom))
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
    let store: ExploreStore
    let edition: HomeEdition
    let note: String?
    let lit: Bool
    let now: Date
    /// Douze secondes d'attente : une lecture d'avance ratée se tait (PassportModel.load), ici on le dit.
    @State private var silent = false
    @State private var online = AppRouter.shared.dock.online
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    private var waiting: Bool { passport.heard.shown == .waiting }
    /// Une note à la fois : celle de la liste, sinon celle du passeport qui manque ou qui date. Sans réseau ni passeport lu, elle n'attend pas.
    private var said: String? {
        if !online, passport.heard.value == nil { return (note ?? "Hors ligne.") + " Ton passeport reviendra avec le réseau." }
        return note ?? (passport.heard.late || passport.heard.shown == .failed || waiting && silent ? "Ton passeport ne répond pas. Tes cafés sont toujours là." : nil)
    }

    var body: some View {
        let first = type.isAccessibilitySize || ShellView.short // l'action passe alors avant les nouvelles : après elles, elle serait sous la barre
        let read = passport.heard.value, city = read?.active?.name ?? edition.city, said = self.said
        VStack(alignment: .leading, spacing: 0) {
            MemberCount(tally: HomeTally(passport.heard), city: city, total: edition.total, lit: lit)
            VStack(alignment: .leading, spacing: 0) {
                HomeSearch().padding(.top, -MemberCount.under) // à cheval sur la couture
                if let said { HomeNote(text: said).padding(.top, T.s4).transition(.unveil(.top)) }
                if first { door.padding(.top, T.s4) }
                if let next = read?.next { Text(next.goal.phrase(next.text)).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.top, T.s4) }
                if let last = read?.recent.first { LastVisit(visit: last, photo: photo(of: last), now: now).padding(.top, T.s4) }
                if !first { door.padding(.top, T.s5) }
            }
            .padding(.horizontal, T.s4)
            .animation(still ? nil : Motion.change, value: said)
        }
        .onReceive(AppRouter.shared.dock.$online) { if $0 != online { online = $0 } }
        .task(id: waiting) {
            guard waiting else { silent = false; return }
            do { try await Task.sleep(nanoseconds: 12_000_000_000) } catch { return }
            silent = true
        }
    }
    /// Sans compte du membre, l'aplat dit déjà combien de cafés a le guide : le bouton ne le répète pas.
    private var door: some View { HomeMain(title: edition.door(HomeTally(passport.heard) == .bare ? "Explorer \(edition.city)" : edition.all)) }
    private func photo(of visit: Passport.Visit) -> Cafe.Photo? { store.cafes.first { $0.id == visit.place.id }?.photo }
}

/// L'aplat Cobalt : la ville, le nombre, un grain par café. Il monte sous l'heure.
private struct MemberCount: View {
    let tally: HomeTally
    let city: String
    let total: Int
    let lit: Bool
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .title2) private var words: CGFloat = 27
    /// Ce que l'aplat garde sous la recherche : la moitié du champ.
    static let under = DesignTokens.fieldH / 2

    var body: some View {
        content.padding(.horizontal, T.s4).padding(.bottom, T.s5 + Self.under)
            .frame(maxWidth: .infinity, minHeight: 330 + Self.under, alignment: .topLeading)
            .topTitle() // l'aplat passé, l'heure retrouve son papier
            .background { T.cobalt.padding(.top, -600) } // tirée vers le bas, la page reste Cobalt
    }

    @ViewBuilder private var content: some View {
        switch tally {
        case .count(let n, let target): count(n, target)
        case .start: named("Ton premier tampon\nt’attend au comptoir.")
        case .bare: named(total == 0 ? nil : "\(HomeEdition.cafes(total))\ndans le guide.")
        }
    }
    private var tape: some View { TapedTitle(city, tone: .cobalt, size: .points(24)) }

    /// Sans nombre à montrer, la ville tient l'affiche d'une marge à l'autre, et une phrase en Miel prend la place des grains.
    private func named(_ line: String?) -> some View {
        VStack(alignment: .leading, spacing: T.s5) {
            PosterFit(city, tone: .cobalt, cap: 124, slams: false).dynamicTypeSize(.large).slam(when: lit, em: 90) // un dessin, comme le nombre : d'une marge à l'autre à toutes les tailles de texte
            if let line { PosterFit(line, tone: .cobalt, cap: words, ink: T.miel, slams: false).accessibilityRemoveTraits(.isHeader) }
        }
        .padding(.top, 80)
    }

    private func count(_ n: Int, _ target: Int) -> some View {
        VStack(alignment: .leading, spacing: T.s4) {
            tape
            Group {
                if type.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: T.s4) {
                        digits(n)
                        PosterFit("\(n == 1 ? "café" : "cafés") sur \(target)", tone: .cobalt, slams: false)
                    }
                } else {
                    HStack(alignment: .bottom, spacing: 14) { // les mots gardent leur place, le nombre prend le reste
                        digits(n).layoutPriority(1)
                        PosterFit("\(n == 1 ? "café" : "cafés")\nsur \(target)", tone: .cobalt, cap: words, slams: false).frame(width: words * 4.4)
                    }
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(n) \(n == 1 ? "café" : "cafés") sur \(target)")
            BeanCount(done: n, of: target, tone: .cobalt)
        }
        .padding(.top, T.s1)
    }
    /// Le nombre est un dessin : sa taille ne suit pas celle du texte, les mots à côté si. Calé sur l'encre : son pied est exactement celui des mots.
    private func digits(_ n: Int) -> some View {
        PosterFit("\(n)", cap: 158, ink: T.miel, slams: false).dynamicTypeSize(.large).slam(when: lit, em: 120)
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
        .buttonStyle(PressStyle())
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
