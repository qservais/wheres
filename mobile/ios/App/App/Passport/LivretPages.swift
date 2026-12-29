import SwiftUI

// Les pages du livret, sauf celle des tampons (PassportPages.swift) : la ville en cours, ses quartiers, la semaine, les villes. Une composition chacune,
// et une unité par niveau : des cafés sur la ville, des quartiers sur leur page, des mois sur les tampons. Le pied dit le chapitre (`Feuillet`).

/// Le titre d'une page, et au feutre, en face, où l'on en est.
struct FeuilleTitle: View {
    let text: String
    var note: String?
    /// Une note courte tient sur sa ligne, et c'est le titre qui passe à la ligne ; une longue en prend deux.
    static func short(_ note: String?) -> Bool { (note ?? "").count < 14 }
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        let line = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s1)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: T.s2))
        line {
            let short = Self.short(note)
            SectionTitle(text: text).frame(maxWidth: big || short ? .infinity : nil, alignment: .leading).layoutPriority(1)
            if let note {
                felt(note).fixedSize(horizontal: !big && short, vertical: false).rotationEffect(.degrees(big ? 0 : -2.5))
                    .frame(maxWidth: big || short ? nil : .infinity, alignment: .trailing) // longue, elle prend ce que le titre laisse
            }
        }
    }
    private func felt(_ note: String) -> some View {
        Text(note).font(Annotation.font(17)).foregroundStyle(T.tomateText).multilineTextAlignment(size.isAccessibilitySize ? .leading : .trailing).lineLimit(2).minimumScaleFactor(0.8)
    }
}

// MARK: La ville

/// La ville en cours, du plus large au plus précis, une unité par niveau : sur l'aplat, les cafés de la ville ; dessous, ses quartiers finis ;
/// puis le quartier le plus près de l'être, et le bouton qui mène à ses cafés manquants.
struct VillePage: View {
    let passport: Passport
    /// Tourner jusqu'à une autre page du livret (les quartiers, les tampons, les villes).
    var turn: (Feuille) -> Void = { _ in }
    let open: (Passport.Slot) -> Void
    static let foot = "Tourne la page"
    var body: some View {
        // « Mes villes » se tient près du nom de la ville dès qu'il y en a plusieurs.
        let villes: (() -> Void)? = passport.cities.count > 1 ? { turn(.villes(0)) } : nil
        if let city = passport.active {
            if city.complete { VilleComplete(city: city, art: Self.finished[city.slug], villes: villes) }
            else { VilleEnCours(passport: passport, city: city, villes: villes, turn: turn, open: open) }
        } else { VilleVierge() }
    }
    /// Le dessin d'une ville complète, comme sur le site (CITY_COMPLETE_STICKERS, src/lib/stickers.ts) : l'API ne le donne pas. Une autre ville : son timbre.
    private static let finished = ["liege": "/brand/stickers/png/06-city-complete-liege.png"]
    /// Le prochain sticker est-il déjà dit par cette page ? Sinon la racine le pose sous le livret. Le premier tampon prend sa place sur la page ;
    /// le quartier visé le montre ; le carnet complet compte des quartiers finis, que la page écrit déjà.
    static func shows(_ p: Passport) -> Bool {
        guard let next = p.next?.goal, let city = p.active, !city.complete, city.cafes > 0 else { return false }
        if Livret.premier(p, in: city.slug) != nil { return false }
        guard let near = Livret.proche(p, in: city.slug) else { return true }
        return near == next || next.id == "carnet-complet:\(city.slug)"
    }
    /// Un petit écran resserre l'aplat du haut : le pied de la page reste au-dessus de la barre.
    static var head: CGFloat { ShellView.short ? 192 : 232 }
}

private struct VilleEnCours: View {
    let passport: Passport
    let city: Passport.City
    let villes: (() -> Void)?
    let turn: (Feuille) -> Void
    let open: (Passport.Slot) -> Void
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        Feuillet(inset: false, foot: VillePage.foot) {
            VStack(spacing: 0) {
                // La case du palier n'est cernée que si la page dit ce palier, dessous. Après le premier tampon elle parle du tampon : pas de cerne muet.
                VilleHead(city: city, goal: Livret.premier(passport, in: city.slug) == nil ? Livret.palier(passport.next?.goal, in: city.slug) : nil, villes: villes)
                if city.cafes == 0 { VilleDepart() }
                else if let first = Livret.premier(passport, in: city.slug) { below { EmptyView() } aim: { EmptyView() } read: { PremierTampon(visit: first, city: city.name) { turn(.tampons(0)) }; gap } action: { explore() } }
                else if let near = Livret.proche(passport, in: city.slug) {
                    below { quartiers } aim: { Cible(goal: near) } read: { gap; Sortie(goal: near, open: open).padding(.bottom, Sortie.spare(near) ? T.s2 : 0); gap } action: { missing(near) }
                }
                else { below { quartiers } aim: { EmptyView() } read: { gap; goal; gap } action: { explore() } }
            }
        }
    }
    /// Ce qui se lit, puis ce qui se fait. La place en trop se partage entre les lignes (`gap`) : sur un grand écran, aucun vide ne s'ouvre d'un
    /// seul tenant au-dessus du bouton ; sur un petit, il n'y en a pas. Très grand texte : le niveau des quartiers (`lead`) garde sa place avant
    /// l'action, comme en taille normale ; puis ce que l'action vise (`aim` : le quartier et son compte), collé à elle, sinon « Voir les cafés
    /// manquants » ne disait pas de quel quartier ; l'action passe avant le reste, et son corps s'arrête à deux lignes : elle ne domine pas la page.
    private func below<Lead: View, Aim: View, Read: View, Act: View>(@ViewBuilder _ lead: () -> Lead, @ViewBuilder aim: () -> Aim, @ViewBuilder read: () -> Read, @ViewBuilder action: () -> Act) -> some View {
        let big = size.isAccessibilitySize
        return VStack(alignment: .leading, spacing: 0) {
            if big {
                lead().padding(.top, T.s2)
                aim().padding(.top, T.s3).padding(.bottom, T.s2 - T.s3) // huit points du bouton : ils se lisent ensemble
                action().dynamicTypeSize(...DynamicTypeSize.accessibility2).padding(.top, T.s3)
                VStack(alignment: .leading, spacing: T.s2) { read() }.padding(.top, T.s3)
            } else { lead(); read(); action(); Spacer(minLength: 0).frame(maxHeight: T.s2) }
        }
        .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.bottom, big ? T.s4 : 0).frame(maxHeight: .infinity)
    }
    private var gap: some View { Spacer(minLength: T.s1) }
    /// « Quartiers terminés · 1 sur 8 » : la page des quartiers ne se cache plus derrière le nom de la ville.
    @ViewBuilder private var quartiers: some View {
        let q = Livret.quartiers(passport, in: city.slug)
        if q.of > 0 { QuartiersLine(done: q.done, of: q.of) { turn(.quartiers(city.slug, 0)) } }
    }
    @ViewBuilder private var goal: some View {
        // Sans la ligne des quartiers au-dessus de lui, le dessin reprend sa grande taille.
        let lined = Livret.quartiers(passport, in: city.slug).of > 0, side: CGFloat = ShellView.short ? (lined ? 56 : 76) : lined ? 64 : 100
        if let next = passport.next { NextSticker(goal: next.goal, text: next.text, side: side, open: open).padding(.top, T.s2) }
        else if let hint = city.progress?.hint { Text(hint).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.top, T.s3) }
    }
    private func explore() -> some View {
        Button { router.go(city.path + "?nonvisites=1#toutes") } label: { Label("Continuer à explorer", kit: .explore) }.buttonStyle(ActStyle(main: true))
            .accessibilityLabel("Explorer \(city.name), les cafés pas encore visités").accessibilityInputLabels(["Continuer à explorer", "Explorer \(city.name)"])
    }
    /// Les cafés qui manquent à ce quartier, si le lien du site les filtre ; sinon le bouton ne promet que la ville.
    @ViewBuilder private func missing(_ near: Passport.Goal) -> some View {
        if let path = Livret.manquants(near, path: city.path) {
            Button { router.go(path) } label: { Label("Voir les cafés manquants", kit: .explore) }.buttonStyle(ActStyle(main: true))
                .accessibilityLabel("Voir les cafés manquants du quartier \(near.name)").accessibilityInputLabels(["Voir les cafés manquants", "Cafés manquants"])
                // Très grand texte : le compte du quartier est écrit juste au-dessus (`Cible`), VoiceOver le dit avec le bouton. En taille normale,
                // la ligne du quartier vient de le dire.
                .accessibilityValue(size.isAccessibilitySize ? Cible.count(near) : "")
        } else { explore() }
    }
}

/// L'aplat Cobalt du haut. Le timbre a sa colonne : le nom de la ville ne passe jamais dessous. Avec plusieurs villes, le timbre y mène.
private struct VilleHead: View {
    let city: Passport.City
    let goal: Int?
    var villes: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize, short = ShellView.short
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(alignment: .top, spacing: T.s2) {
                VStack(alignment: .leading, spacing: T.s2) {
                    Text("Ma ville en cours").font(.subheadline.bold()).dynamicTypeSize(...DynamicTypeSize.accessibility3) // au-delà, elle dominerait le nom de la ville
                    // Très grand texte : calé sur la largeur comme en taille normale, sinon le nom de la ville devenait plus petit que les mots autour.
                    PosterFit(city.name, tone: .cobalt, cap: 92, budget: big ? nil : short ? 66 : 84, lines: 1...2, slams: false).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if city.stamp != nil, !big { stamp }
            }
            if let villes, big || city.stamp == nil { VillesLink(act: villes) } // sans timbre, le lien s'écrit sous le nom
            Spacer(minLength: 0)
            VilleCount(city: city, ink: T.miel).dynamicTypeSize(...DynamicTypeSize.accessibility3)
            if let p = city.progress, p.target > 0 { CityCells(done: p.current, of: p.target, goal: goal).accessibilityHidden(true) } // le compte est écrit
        }
        .foregroundStyle(T.crema)
        .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.vertical, short ? T.s2 : T.s4)
        .frame(maxWidth: .infinity, minHeight: VillePage.head, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true) // la place en trop va dessous : jamais de vide entre le nom et le compte
        .background { ZStack { T.cobalt; Trame(.grain, tone: .cobalt) } }
    }
    @ViewBuilder private var stamp: some View {
        let art = StickerArt(path: city.stamp, side: 88).rotationEffect(.degrees(6))
        if let villes {
            Button(action: villes) {
                VStack(spacing: 0) {
                    art
                    HStack(spacing: 2) { Text("Mes villes").font(.footnote.bold()).lineLimit(1); KitIcon(.chevronRight, size: 12) }.fixedSize()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).padding(.top, -T.s2)
            .accessibilityElement(children: .ignore).accessibilityLabel("Mes villes").accessibilityHint("Ouvre la page de tes villes").accessibilityAddTraits(.isButton)
        } else { art.padding(.top, -T.s2) }
    }
}

/// « Mes villes », écrit : pour le très grand texte, ou une ville sans timbre.
private struct VillesLink: View {
    var ink = T.crema
    let act: () -> Void
    var body: some View {
        Button(action: act) {
            HStack(spacing: T.s1) { Text("Mes villes").font(.subheadline.bold()).underline(); KitIcon(.chevronRight, size: 14) }
                .foregroundStyle(ink).frame(minHeight: T.tap, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityHint("Ouvre la page de tes villes")
    }
}

/// « 12 cafés différents visités sur 38 » : le nombre en Bowlby, son unité entière à côté. Ici on compte des cafés, rien d'autre.
private struct VilleCount: View {
    let city: Passport.City
    let ink: Color
    @ScaledMetric(relativeTo: .title2) private var tall: CGFloat = 25
    var body: some View {
        let n = city.progress?.current ?? city.cafes
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(tight: n.formatted(.number.locale(Locale(identifier: "fr_BE"))), size: tall).font(.custom("BowlbyOne-Regular", fixedSize: tall)).foregroundStyle(ink)
            Text(Self.unit(city, n)).font(.subheadline.bold()).lineLimit(2).minimumScaleFactor(0.9).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(Self.spoken(city))
    }
    /// Sans cible connue, on ne dit pas « sur ».
    static func unit(_ city: Passport.City, _ n: Int) -> String {
        guard let p = city.progress else { return n < 2 ? "café visité" : "cafés différents visités" }
        return n < 2 ? "café visité sur \(p.target)" : "cafés différents visités sur \(p.target)"
    }
    static func spoken(_ city: Passport.City) -> String {
        let n = city.progress?.current ?? city.cafes, count = "\(n.formatted(.number.locale(Locale(identifier: "fr_BE"))))\u{00A0}\(unit(city, n))"
        return city.complete ? count + ". Ville complète." : count
    }
}

/// Le niveau des quartiers, en une ligne qui s'ouvre : combien sont finis, sur combien.
private struct QuartiersLine: View {
    let done: Int, of: Int
    let act: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        let line = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: T.s2))
        Button(action: act) {
            line {
                Text("Quartiers terminés").font(.subheadline.weight(.heavy)).frame(maxWidth: big ? nil : .infinity, alignment: .leading)
                HStack(spacing: T.s1) {
                    Text("\(done) sur \(of)").font(.custom("BowlbyOne-Regular", size: 15, relativeTo: .subheadline))
                    KitIcon(.chevronRight, size: 14)
                }
            }
            .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading).contentShape(Rectangle())
            .overlay(alignment: .bottom) { T.cobalt.frame(height: 1) }
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel("Quartiers terminés\u{00A0}: \(done) sur \(of)").accessibilityHint("Ouvre la page des quartiers").accessibilityAddTraits(.isButton)
    }
}

/// Très grand texte : le quartier que vise « Voir les cafés manquants », son nom en Bowlby et son compte, juste avant le bouton. En taille normale,
/// la ligne `Sortie` le dit déjà au-dessus de lui. VoiceOver l'entend dans le bouton (son libellé nomme le quartier, sa valeur le compte).
private struct Cible: View {
    let goal: Passport.Goal
    static func count(_ goal: Passport.Goal) -> String { "\(plural(goal.current, "café visité", "cafés visités")) sur \(goal.target)" }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Trois lignes au plus, et un mot long rétrécit plutôt que de se couper.
            Text(goal.name.poster).font(.custom("BowlbyOne-Regular", size: 17, relativeTo: .headline)).lineLimit(3).minimumScaleFactor(0.7)
            Text(Self.count(goal)).font(.subheadline.bold())
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3) // comme le compte de la ville : au-delà, il chasserait le bouton de l'écran
        .accessibilityHidden(true)
    }
}

/// La prochaine sortie : un quartier, son sticker imprimé d'avance en une encre, et ses cafés comptés. Le toucher ouvre le sticker.
/// Très grand texte : le nom et le compte sont montés au-dessus du bouton (`Cible`) ; il reste ici le sticker à gagner, sous lui.
private struct Sortie: View {
    let goal: Passport.Goal
    let open: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    /// Petit écran, un seul café manquant : la note au feutre cède sa ligne. Le compte, dessous, dit la même chose, et la page rend 8 points entre lui
    /// et le bouton, qui s'y collait (4 points, 12 ainsi).
    @MainActor static func spare(_ goal: Passport.Goal) -> Bool { ShellView.short && goal.target - goal.current == 1 }
    var body: some View {
        let big = size.isAccessibilitySize, side: CGFloat = big ? 96 : ShellView.short ? 56 : 64, left = goal.target - goal.current
        let line = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
        Button { open(.toWin(goal)) } label: {
            line {
                StickerSlot(art: goal.art, id: goal.id, side: side).frame(width: side, height: side)
                VStack(alignment: .leading, spacing: 1) {
                    // Le feutre fête le dernier café ; le compte, dessous, reste écrit en clair.
                    if left == 1, !big, !Self.spare(goal) { Text("plus qu’un café\u{00A0}!").font(Annotation.font(16)).foregroundStyle(T.tomateText).rotationEffect(.degrees(-2.5), anchor: .leading).lineLimit(1).minimumScaleFactor(0.85) } // 13 pt au moins
                    else if big || !Self.spare(goal) { Text(left == 1 ? "Plus qu’un café" : "Le plus près d’être fini").font(.footnote.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
                    if !big {
                        Text(goal.name.poster).font(.custom("BowlbyOne-Regular", size: 17, relativeTo: .headline)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(Cible.count(goal)).font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .multilineTextAlignment(.leading)
            }
            .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("Quartier le plus près d’être fini\u{00A0}: \(goal.name), \(Cible.count(goal))").accessibilityHint("Montre son sticker")
    }
}

/// Le tout premier passage : son cachet, son café, sa ville et son jour, dès le retour du ticket. Le toucher tourne jusqu'à la page des tampons.
private struct PremierTampon: View {
    let visit: Passport.Visit
    let city: String
    let act: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize, sure = visit.status == .confirmed, side: CGFloat = big ? 180 : ShellView.short ? 104 : 124
        let line = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
        Button(action: act) {
            line {
                CachetView(id: visit.id, day: visit.day, side: side, pale: !sure).frame(width: side, height: (side * 0.69).rounded(.up)) // 0,69 : la boîte d'un cachet de travers
                VStack(alignment: .leading, spacing: 2) {
                    Text((sure ? "Ton premier tampon" : "Ta première visite").poster).font(.custom("BowlbyOne-Regular", size: 16, relativeTo: .headline)).fixedSize(horizontal: false, vertical: true)
                    Text(visit.place.shortName).font(.subheadline.weight(.heavy)).lineLimit(big ? nil : 2)
                    Text("\(Livret.quand(visit.day, now: Clock.now()))\u{00A0}· \(city)").font(.footnote.weight(.semibold))
                    if !sure { Text(visit.status.label).font(.footnote) }
                }
                .multilineTextAlignment(.leading)
            }
            .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).padding(.top, T.s3)
        .unveil() // le papier se pose une fois ; le choc du tampon a eu lieu au comptoir
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(sure ? "Ton premier tampon" : "Ta première visite")\u{00A0}: \(visit.place.shortName), \(Jour.full(visit.day)), \(city), \(visit.status.label)").accessibilityHint("Ouvre la page des tampons")
    }
}

/// Le prochain sticker, imprimé d'avance en une encre, et ce qu'il reste à faire.
struct NextSticker: View {
    let goal: Passport.Goal
    let text: String
    let side: CGFloat
    let open: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let line = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
        Button { open(.toWin(goal)) } label: {
            line {
                StickerSlot(art: goal.art, id: goal.id, side: side).frame(width: side, height: side)
                Text(goal.phrase(text))
                    .font(.body.weight(.heavy)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading)
        }
        .buttonStyle(PressStyle()).accessibilityElement(children: .combine)
    }
}

/// Aucun café encore : le grain tamponne déjà son passeport.
private struct VilleDepart: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let side: CGFloat = ShellView.short ? 84 : 104
        VStack(alignment: .leading, spacing: 0) {
            if size.isAccessibilitySize { find.padding(.bottom, T.s4) } // l'action d'abord : sous la phrase, la barre la cachait
            HStack(spacing: T.s3) {
                if !size.isAccessibilitySize { GrainView(.checkIn).frame(width: side, height: side).accessibilityHidden(true) }
                Text("Pousse la porte d’un café, puis touche le tampon jaune.").font(.subheadline.weight(.heavy)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            }
            if !size.isAccessibilitySize { Spacer(minLength: T.s2); find; Spacer(minLength: 0).frame(maxHeight: T.s2) }
        }
        .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.top, T.s3).padding(.bottom, size.isAccessibilitySize ? T.s4 : 0).frame(maxHeight: .infinity)
    }
    private var find: some View { Button { router.choose(.home) } label: { Label("Trouver un café", kit: .explore) }.buttonStyle(ActStyle(main: true)) }
}

/// La première fois : une vraie page de garde, sans un chiffre.
private struct VilleVierge: View {
    var body: some View {
        Feuillet(inset: false, foot: VillePage.foot) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    PosterFit("Ton passeport est vierge", tone: .cobalt, cap: 58, budget: VillePage.head - 44, lines: 2...3, slams: false)
                    Spacer(minLength: 0)
                }
                .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: VillePage.head, alignment: .topLeading)
                .background { ZStack { T.cobalt; Trame(.grain, tone: .cobalt) } }
                VilleDepart()
            }
        }
    }
}

/// Toutes les cases sont pleines : la page entière passe au Miel. Avec d'autres villes, le bouton y mène : ici, plus rien ne reste à faire.
private struct VilleComplete: View {
    let city: Passport.City
    let art: String?
    let villes: (() -> Void)?
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize, short = ShellView.short
        Feuillet(tone: T.miel, corner: T.cobalt, inset: false, foot: "Ville complète") {
            VStack(alignment: .leading, spacing: short ? T.s2 : T.s3) {
                PosterFit(city.name, tone: .miel, cap: 96, budget: big ? nil : short ? 92 : 120, lines: 1...2, slams: false)
                // Les cases pleines et la note au feutre disent le compte ; sans cible connue, il s'écrit.
                if let p = city.progress, p.target > 0 { CityCells(done: p.current, of: p.target, goal: nil, tone: .miel, label: VilleCount.spoken(city)) }
                else { VilleCount(city: city, ink: T.espresso).foregroundStyle(T.cobalt) }
                Spacer(minLength: 0)
                trophy(short ? 0.86 : 1).frame(maxWidth: .infinity)
                Spacer(minLength: 0)
                foot(big)
            }
            .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.top, T.s4).padding(.bottom, big ? T.s4 : 0).frame(maxHeight: .infinity)
            .background { ZStack { T.miel; Trame(.grain, tone: .miel) } }
        }
    }
    @ViewBuilder private func trophy(_ k: CGFloat) -> some View {
        if let art { StickerView(art: art, id: "city-complete-\(city.slug)", side: 196 * k, tilted: false, label: "Sticker de la ville complète").rotationEffect(.degrees(-6)).frame(height: 140 * k) }
        else if city.stamp != nil { StickerArt(path: city.stamp, side: 176 * k).rotationEffect(.degrees(-6)).frame(height: 140 * k) }
    }
    private func foot(_ big: Bool) -> some View {
        let line = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
        return line {
            if let p = city.progress {
                Text("les \(p.target), tous\u{00A0}!").font(Annotation.font(18)).foregroundStyle(T.espresso).rotationEffect(.degrees(big ? 0 : -3)).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
            }
            if let villes { Button("Mes villes", action: villes).buttonStyle(ActStyle()).accessibilityHint("Ouvre la page de tes villes") }
            else { Button("Voir les cafés") { router.go(city.path) }.buttonStyle(ActStyle()) }
        }
    }
}

// MARK: Les quartiers

/// L'album des quartiers : imprimés d'avance en une encre, en couleurs une fois gagnés. Leur place ne bouge pas.
struct QuartiersPage: View {
    let city: String
    let slots: [Passport.Slot]
    let at: Int
    let room: CGFloat
    /// La hauteur de la page entière, quand elle est connue : les dessins s'y règlent, et le dernier compte ne glisse pas sous le pied.
    var high: CGFloat?
    let open: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let big = size.isAccessibilitySize, held = slots.filter { if case .held = $0 { true } else { false } }.count
        let page = Livret.part(slots, at, Livret.quartiersParPage), columns = big ? 1 : page.full > 4 ? 3 : 2 // quatre au plus : deux colonnes, en plus grand
        let wide = min(columns == 2 ? 118 : 100, (room - T.s2 * CGFloat(columns - 1)) / CGFloat(columns))
        let side = big ? 120 : max(64, min(wide, fit(page.items, columns) ?? wide))
        let pages = Livret.pages(slots.count, max(1, page.full))
        Feuillet(tone: T.crema, corner: T.cobalt, foot: pages > 1 ? "Quartiers · \(at + 1)/\(pages)" : "Quartiers") {
            VStack(alignment: .leading, spacing: T.s3) {
                // Trop long pour sa ligne, le titre perd la ville, que l'intercalaire porte déjà : il ne prend pas deux lignes aux dessins.
                FeuilleTitle(text: big || !long ? "Quartiers de \(city)" : "Quartiers", note: "\(held) sur \(slots.count)")
                Rangs(columns: columns, gap: T.s2, rowGap: T.s3) {
                    ForEach(page.items) { s in QuartierCell(slot: s, side: side, open: open) }
                }
            }
        }
    }
    /// « Quartiers de Liège » en Bowlby 21 tient-il à côté de la note au feutre ? Une estimation : 15,5 points par capitale.
    private var long: Bool { CGFloat("Quartiers de \(city)".count) * 15.5 > room - 76 }
    /// Le côté d'un dessin pour que toutes les rangées tiennent au-dessus du pied : le titre, le nom (deux lignes s'il est long) et le compte
    /// prennent leur place d'abord.
    private func fit(_ items: [Passport.Slot], _ columns: Int) -> CGFloat? {
        guard let high, !items.isEmpty else { return nil }
        let rows = CGFloat((items.count + columns - 1) / columns)
        let names: CGFloat = items.contains { $0.name.count > (columns == 2 ? 15 : 11) } ? 36 : 18
        return ((high - T.tap - T.s4 - 30 - T.s3 - T.s3 * (rows - 1)) / rows - names - 22 - T.s1 * 2).rounded(.down)
    }
}

private struct QuartierCell: View {
    let slot: Passport.Slot
    let side: CGFloat
    let open: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Button { open(slot) } label: {
            VStack(spacing: T.s1) {
                drawing.frame(width: side, height: side)
                Text(slot.name).font(.footnote.bold()).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                state
            }
            .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .top).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(slot.spoken).accessibilityAddTraits(.isButton)
    }
    @ViewBuilder private var drawing: some View {
        switch slot {
        case .held(let s): StickerView(art: s.art, id: s.id, side: side * 1.08) // gagné, il déborde un peu de sa place
        case .toWin(let g): StickerSlot(art: g.art, id: g.id, side: side * 0.98)
        }
    }
    @ViewBuilder private var state: some View {
        switch slot {
        case .held: Text("Gagné".poster).font(.custom("BowlbyOne-Regular", size: 13, relativeTo: .footnote)).padding(.horizontal, T.s2).padding(.top, size.isAccessibilitySize ? T.s2 : 3).background(T.miel) // l'accent a sa place dans l'étiquette
        case .toWin(let g): Text("\(g.current)/\(g.target)").font(.custom("BowlbyOne-Regular", size: 15, relativeTo: .subheadline))
        }
    }
}

// MARK: La semaine

/// Un seul nombre, en très grand, et le grain à vélo à côté de lui. La quête est un billet à détacher.
struct SemainePage: View {
    let streak: Passport.Streak?
    let quest: Passport.Quest?
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let tight: CGFloat = ShellView.short ? 30 : 0 // petit écran : le nombre cède la place, le billet de la quête reste entier
        Feuillet(tone: T.miel, corner: T.cobalt, inset: false, foot: "Semaine") {
            VStack(alignment: .leading, spacing: T.s2) {
                SectionTitle(text: "Cette semaine")
                if let streak { Serie(streak: streak, tall: (quest == nil ? 158 : quest?.done == false ? 92 : 128) - tight) }
                Spacer(minLength: 0)
                if let quest { Quete(quest: quest) }
            }
            .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.top, T.s4).padding(.bottom, size.isAccessibilitySize ? T.s4 : 0).frame(maxHeight: .infinity)
            .background { ZStack { T.miel; Trame(.grain, tone: .miel) } }
        }
    }
}

private struct Serie: View {
    let streak: Passport.Streak
    /// La hauteur du nombre : le bouton de la quête lui en prend un peu.
    let tall: CGFloat
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(alignment: .bottom, spacing: T.s3) {
                if streak.weeks > 0 { number(big) } else { PosterFit("Pas de série en cours", tone: .miel, cap: 40, lines: 2...3, slams: false).frame(maxWidth: .infinity, alignment: .leading) }
                if !big { GrainView(.cycling).frame(width: ShellView.short ? 92 : 112, height: ShellView.short ? 92 : 112).accessibilityHidden(true) } // sa colonne à lui : il ne roule sur aucun chiffre
            }
            if streak.thisWeek, !big, !streak.joker { HStack(spacing: T.s2) { said.frame(maxWidth: .infinity, alignment: .leading); valid(big) } } // le record, en face de l'étiquette
            else {
                if streak.thisWeek { valid(big).frame(maxWidth: .infinity, alignment: big ? .leading : .trailing) }
                said
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
    }
    private func valid(_ big: Bool) -> some View { TapedTitle("Semaine validée", tone: .miel, tilt: big ? 0 : 1.5, size: .points(14)).allowsHitTesting(false).layoutPriority(1) }
    @ViewBuilder private var said: some View {
        if rest.isEmpty { Color.clear.frame(height: 0) } else { Text(rest).font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
    }
    private func number(_ big: Bool) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            // Très grand texte : `PosterFit` s'arrête à 48, et le nombre devenait plus petit que ses mots.
            if big { Text(tight: "\(streak.weeks)", size: 96).font(.custom("BowlbyOne-Regular", fixedSize: 96)).foregroundStyle(T.espresso).lineLimit(1).minimumScaleFactor(0.4).padding(.top, -96 * 0.28).padding(.bottom, -96 * 0.38) }
            else { PosterFit("\(streak.weeks)", tone: .miel, cap: 158, budget: tall, lines: 1...1, ink: T.espresso, slams: false) }
            Text(streak.weeks < 2 ? "semaine de suite" : "semaines de suite").font(.body.weight(.heavy)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            if !big { Scribble(.underline, width: 140, tone: .miel) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func weeks(_ n: Int) -> String { plural(n, "semaine", "semaines") }
    private var spoken: String { [streak.weeks > 0 ? "Série de \(weeks(streak.weeks))." : "Pas de série en cours.", streak.thisWeek ? "Semaine validée." : "", rest].filter { !$0.isEmpty }.joined(separator: " ") }
    private var rest: String {
        var out = streak.thisWeek ? [] : [streak.weeks > 0 ? "Un café confirmé sur place avant dimanche la prolonge." : "Un café confirmé sur place cette semaine en lance une."]
        if streak.joker { out.append("Joker utilisé\u{00A0}: la semaine sautée est pardonnée.") }
        if streak.best > streak.weeks { out.append("Record\u{00A0}: \(weeks(streak.best)).") }
        return out.joined(separator: " ")
    }
}

/// La quête de la semaine : un billet, sa prime sur le talon.
private struct Quete: View {
    let quest: Passport.Quest
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(spacing: T.s3) {
                VStack(alignment: .leading, spacing: T.s1) {
                    Text("Quête de la semaine").font(.footnote.weight(.semibold)).fixedSize(horizontal: false, vertical: true) // sous « Semaine validée », le billet reste une chose à faire
                    Text(quest.label).font(.subheadline.weight(.heavy)).fixedSize(horizontal: false, vertical: true)
                    Text(big || quest.done ? sentence : "Sur place, avant dimanche soir.").font(.footnote).fixedSize(horizontal: false, vertical: true) // la prime est sur le talon
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !big { talon }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Quête de la semaine. \(quest.label). \(sentence)")
            if !quest.done { Button(quest.cta) { router.go(quest.href) }.buttonStyle(SmallAct()) }
        }
        .foregroundStyle(T.cobalt).padding(T.s3).frame(maxWidth: .infinity, alignment: .leading)
        .background { Rectangle().fill(T.paperHi) }.overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: T.stroke) }
    }
    /// Derrière la perforation : la prime, ou la coche une fois versée.
    private var talon: some View {
        VStack(spacing: 0) {
            if quest.done { KitIcon(.checkCircle, size: 30) }
            else { Text("\(quest.woffees)").font(.custom("BowlbyOne-Regular", size: 26, relativeTo: .title2)).foregroundStyle(T.espresso).lineLimit(1).minimumScaleFactor(0.6) }
            Text(quest.woffees < 2 ? "woffee" : "woffees").font(.footnote.bold()).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(width: 64).padding(.leading, T.s3).frame(minHeight: 58)
        .overlay(alignment: .leading) { Perforation().stroke(T.cobalt, style: StrokeStyle(lineWidth: 2, dash: [5, 4])).frame(width: 2) }
    }
    private struct Perforation: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } } }
    private var sentence: String {
        let prime = plural(quest.woffees, "woffee", "woffees")
        return quest.done ? "Réussie. Prime de \(prime) versée. Prochaine quête lundi." : "Une visite confirmée sur place avant dimanche soir, et c’est \(prime)."
    }
}

// MARK: Les villes

/// Les timbres des villes, collés en quinconce comme sur une enveloppe.
struct VillesPage: View {
    let cities: [Passport.City]
    let count: Int
    let room: CGFloat
    /// La hauteur de la page entière, quand elle est connue : trois timbres y tiennent au-dessus du pied.
    var high: CGFloat?
    var foot = "Mes villes"
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let fit = high.map { (($0 - T.tap - T.s4 - 50) / CGFloat(Livret.villesParPage) / 0.7).rounded(.down) } ?? 164
        Feuillet(tone: T.crema, corner: T.cobalt, foot: foot) {
            VStack(alignment: .leading, spacing: size.isAccessibilitySize ? T.s4 : 0) {
                FeuilleTitle(text: "Mes villes", note: plural(count, "ville", "villes")).padding(.bottom, T.s4)
                ForEach(Array(cities.enumerated()), id: \.element.id) { n, c in
                    Button { router.nav.push(.passport(.city(c.slug))) } label: { VilleTimbre(city: c, right: !n.isMultiple(of: 2), side: max(96, min(164, room * 0.55, fit))) }
                        .buttonStyle(PressStyle()).accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private struct VilleTimbre: View {
    let city: Passport.City
    /// Le timbre passe à droite, une ligne sur deux.
    let right: Bool
    let side: CGFloat
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if size.isAccessibilitySize { VStack(alignment: .leading, spacing: T.s2) { words(.leading) }.frame(maxWidth: .infinity, alignment: .leading) }
        else {
            HStack(spacing: T.s3) {
                if !right { stamp }
                words(right ? .trailing : .leading).frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
                if right { stamp }
            }
        }
    }
    private var stamp: some View {
        ZStack {
            if city.stamp != nil { StickerArt(path: city.stamp, side: side) }
            else { Image(decorative: "Visa-city-generic").resizable().scaledToFit().foregroundStyle(T.cobalt).frame(width: side * 0.7, height: side * 0.7) }
        }
        .rotationEffect(.degrees(right ? 3 : -3)).frame(width: side, height: side * 0.7) // un dessin debout déborde sur ses voisins, comme collé à la main
    }
    private func words(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 2) {
            PosterText(text: city.name, font: .custom("BowlbyOne-Regular", size: 18, relativeTo: .title3)).minimumScaleFactor(0.7)
            Text(count).font(.footnote.bold()).lineLimit(size.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.9).accessibilityLabel(spoken)
            Text(state).font(.footnote)
        }
        .foregroundStyle(T.cobalt).multilineTextAlignment(side == .trailing ? .trailing : .leading)
    }
    /// Court, sur une ligne à côté du timbre : sur deux, la dernière ligne glissait sous le timbre suivant. VoiceOver garde la phrase entière.
    private var count: String { city.progress.map { "\(plural($0.current, "café", "cafés")) sur \($0.target)" } ?? plural(city.cafes, "café visité", "cafés visités") }
    private var spoken: String { city.progress.map { "\(plural($0.current, "café visité", "cafés visités")) sur \($0.target)" } ?? count }
    private var state: String { city.complete ? "Ville complète" : city.discovered ? "Ville découverte" : "À découvrir" }
}
