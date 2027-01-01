import SwiftUI

/// La page publique d'un membre, la mienne comprise : son rang, ses cafés confirmés, ses stickers, ses villes, ses avis. Et l'amitié, pour un membre connecté.
struct MemberView: View {
    let handle: String
    let active: Bool
    @StateObject private var desk = Desk<ClubMember>(open: true)
    @EnvironmentObject private var router: AppRouter
    @State private var slot: Passport.Slot?
    @State private var online = true

    private enum Stand { case absent, guest, trouble(Trouble), page(ClubMember?) }
    private var now: Stand {
        if desk.absent { return .absent }
        switch desk.heard.shown {
        case .ready(let member): return .page(member)
        case .failed: return .trouble(online ? .silent : .offline)
        case .guest: return .guest
        case .waiting: return .page(nil)
        }
    }
    private var tone: Tone { switch now { case .absent, .guest: .praline; case .trouble(let why): why.tone; case .page: .cobalt } }
    private var floor: Color { if case .page = now { return T.crema } else { return tone.floor } }

    var body: some View {
        MePaper(title: "Profil", active: active, tone: tone, floor: floor, read: { await desk.follow("/api/members/\(handle)/") }) {
            switch now {
            case .absent: SceneState(tone: .praline, title: "Page\nintrouvable", text: "Ce profil est privé, ou ce pseudo n’existe pas.", pose: .locked) { EmptyView() }
            case .guest:
                SceneState(tone: .praline, title: "Ton passeport\nt’attend", text: "Connecte-toi pour continuer.", pose: .welcome) {
                    Button("Me connecter") { Haptic.action(); router.openLogin(.sheet(next: nil), follow: false) }.buttonStyle(ActStyle(main: true))
                }
            case .trouble: Unavailable(kept: "Rien n’est perdu.", full: true) { desk.retry() }
            case .page(let member): MemberHead(handle: member?.handle ?? handle, member: member)
            }
        } content: {
            if case .page(let member) = now { MeColumn { if let member { sections(member) } else { MeShape(rows: 4) } } }
        }
        .onReceive(router.dock.$online) { online = $0 }
        .stickerPage($slot, router)
    }

    @ViewBuilder private func sections(_ member: ClubMember) -> some View {
        if desk.heard.late { OfflineBanner(text: "\(Trouble.now.title). Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
        MemberFriendship(member: member, model: router.mine)
        if !member.crowns.isEmpty { MeGroup(title: member.friend?.state == .me ? "Mes couronnes" : "Couronnes du comptoir") { CrownRows(crowns: member.crowns) } }
        if !member.stamps.isEmpty { MemberStamps(stamps: member.stamps, mine: member.friend?.state == .me) }
        if !member.stickers.isEmpty { MemberStickers(stickers: member.stickers) { slot = $0 } }
        if !member.visas.isEmpty { MemberVisas(visas: member.visas) }
        if !member.reviews.isEmpty { MemberReviews(reviews: member.reviews) }
        SiteRow(title: "Voir le classement", kit: .trophy, path: "/fr/classement/")
    }
}

/// Le pseudo en affiche, ses nombres en Miel, et deux stickers de sa planche collés à côté. Le pseudo est là avant la réponse : on le connaît déjà.
private struct MemberHead: View {
    let handle: String
    let member: ClubMember?
    @Environment(\.dynamicTypeSize) private var size
    private var big: Bool { size.isAccessibilitySize }
    private var alone: Bool { big || HandlePoster.longest(handle, 7) > 9 }
    /// Un pseudo sans tiret prend toute la largeur, comme celui qui n'a qu'un ou deux stickers : ils sont déjà en grand plus bas.
    private var pair: [ClubMember.Sticker] { alone ? [] : (member?.stickers.count ?? 0) > 2 ? Array((member?.stickers ?? []).filter { $0.art != nil }.prefix(2)) : [] }

    /// Sans sticker à côté, le pseudo prend la largeur ; tant qu'on ne sait pas, il garde leur place.
    private var cap: CGFloat { pair.isEmpty && (alone || member != nil) ? 104 : 66 }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            HStack(alignment: .top, spacing: T.s2) {
                HandlePoster(handle: handle, tone: .cobalt, cap: cap, most: 7, slams: true).topTitle().accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading)
                if !pair.isEmpty { stuck }
            }
            if let member { tally(member) } else { EmptyLine(width: 220, height: 30, tone: .cobalt).padding(.vertical, T.s2) }
        }
        .foregroundStyle(T.crema)
        .padding(.top, 76).padding(.horizontal, T.s4).padding(.bottom, T.s5 + 10).frame(maxWidth: .infinity, alignment: .leading)
        .background { T.cobalt.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed(handle))).ignoresSafeArea(edges: .top) }
    }
    /// Un décor : ils se lisent et s'ouvrent dans « Stickers collés ».
    private var stuck: some View {
        VStack(spacing: -18) {
            ForEach(Array(pair.enumerated()), id: \.element.id) { n, s in
                StickerView(art: s.art, id: s.id, side: n == 0 ? 104 : 82).padding(.leading, n == 0 ? 0 : 32)
            }
        }
        .frame(width: 124).unveil(from: .trailing).allowsHitTesting(false).accessibilityHidden(true)
    }

    private func tally(_ member: ClubMember) -> some View {
        Flow(spacing: big ? T.s3 : T.s5) {
            count("\(member.cafes)", member.cafes == 1 ? "café" : "cafés")
            if let rank = member.rank { count("\(rank)", "au classement", nth: rank == 1 ? "er" : "e") }
            count("\(member.stickerCount)", member.stickerCount == 1 ? "sticker" : "stickers")
            if !member.crowns.isEmpty {
                HStack(spacing: T.s2) {
                    count("\(member.crowns.count)", member.crowns.count == 1 ? "couronne" : "couronnes")
                    AmeArt.tasseCouronnee.image.resizable().scaledToFit().frame(width: 34, height: 34).padding(7).background(T.crema, in: Circle())
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([member.rank.map { "Rang \($0)" }, plural(member.cafes, "café confirmé", "cafés confirmés"), plural(member.stickerCount, "sticker", "stickers"), member.crowns.isEmpty ? nil : plural(member.crowns.count, "couronne", "couronnes")].compactMap { $0 }.joined(separator: " · "))
    }
    /// `nth` : la fin du rang, en plus petit et dans la même encre.
    private func count(_ n: String, _ what: String, nth: String = "") -> some View {
        let number = Text(n).font(.custom("BowlbyOne-Regular", fixedSize: 44)), end = Text(nth).font(.custom("BowlbyOne-Regular", fixedSize: 24))
        // Le mot sous son nombre : les trois tiennent sur une ligne. En très grand texte, à côté : un nombre par ligne, pas deux.
        let layout = big ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: T.s3)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        return layout {
            (number + end).foregroundColor(T.miel).fixedSize().padding(.vertical, -T.s2)
            Text(what).font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Ses cafés confirmés : un cachet par café, sans date (elle ne se partage pas). Les premiers, puis tous à la demande.
private struct MemberStamps: View {
    let stamps: [ClubMember.Stamp]
    let mine: Bool
    @EnvironmentObject private var router: AppRouter
    @State private var all = false
    @State private var width: CGFloat = 361
    @Environment(\.dynamicTypeSize) private var size

    private var columns: Int { size.isAccessibilitySize ? 2 : 3 }
    private var shown: [ClubMember.Stamp] { all || stamps.count <= 7 ? stamps : Array(stamps.prefix(6)) }
    private var side: CGFloat { max(72, min(112, (width - T.s3 * CGFloat(columns - 1)) / CGFloat(columns) - 4)) }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            TapedTitle(mine ? "Mes tampons" : "Ses tampons", size: .points(28))
            Text(mine ? "Tes cafés confirmés sur place." : "Ses cafés confirmés sur place.").font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            if let only = stamps.first, stamps.count == 1, !size.isAccessibilitySize { alone(only) } else { grid }
            if !all, stamps.count > 7 { Button("Voir les \(stamps.count) cafés") { all = true }.buttonStyle(SmallAct()) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: T.s3, alignment: .top), count: columns), spacing: T.s4) {
            ForEach(shown, id: \.url) { stamp in
                Button { router.go(stamp.url) } label: { cell(stamp) }.buttonStyle(PressStyle()).accessibilityLabel(stamp.name).accessibilityHint("Ouvre la fiche")
            }
        }
        .background { GeometryReader { g in Color.clear.onAppear { width = g.size.width }.onChange(of: g.size.width) { width = $0 } } }
    }
    /// Un seul cachet : en grand, le nom du café à côté.
    private func alone(_ stamp: ClubMember.Stamp) -> some View {
        Button { router.go(stamp.url) } label: {
            HStack(spacing: T.s4) {
                CachetView(id: stamp.url, day: nil, side: 176, core: .bean)
                PosterFit(stamp.name, cap: 26, slams: false).frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityElement(children: .ignore).accessibilityLabel(stamp.name).accessibilityHint("Ouvre la fiche").accessibilityAddTraits(.isButton)
    }
    private func cell(_ stamp: ClubMember.Stamp) -> some View {
        VStack(spacing: T.s2) {
            CachetView(id: stamp.url, day: nil, side: side, core: .bean)
            Text(stamp.name).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: T.tap, alignment: .top)
    }
}

/// Demander, répondre, ou partager sa propre page : c'est elle, le lien d'invitation.
private struct MemberFriendship: View {
    let member: ClubMember
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            switch member.friend?.state {
            case nil:
                Text(member.sees).font(.subheadline).foregroundStyle(T.muted)
                Button("Me connecter pour l’ajouter") { Haptic.action(); router.openLogin(.sheet(next: nil), follow: false) }.buttonStyle(ActStyle())
            case .me:
                Text("C’est ta page publique. Envoie-la\u{00A0}: qui l’ouvre avec son compte peut te demander en ami.").font(.body).foregroundStyle(T.cobalt)
                Partager(SitePath.url("/fr/membres/\(member.handle)/"), .profil(member.handle)) { Label("Partager mon lien", kit: .share) }.buttonStyle(ActStyle(main: true))
            case .some(.none):
                Text(member.sees).font(.subheadline).foregroundStyle(T.muted)
                act("Demander en ami", .request, kit: .plus)
            case .out: Label("Demande envoyée, en attente", kit: .clock).font(.body.bold()).foregroundStyle(T.cobalt)
            case .in:
                Text("\(member.handle) te demande en ami. \(member.sees)").font(.body).foregroundStyle(T.cobalt)
                act("Accepter", .accept, kit: .check)
                SiteRow(title: "Voir mes demandes", kit: .profile, path: "/fr/profil/amis/")
            case .friends: Label("Vous êtes amis", kit: .checkCircle).font(.body.bold()).foregroundStyle(T.cobalt)
            case .blocked: SiteRow(title: "Tu as bloqué ce membre", kit: .lock, detail: "Gérer dans les réglages", path: "/fr/profil/parametres/#bloques")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func act(_ title: String, _ act: FriendAct, kit: KitIcon.Name) -> some View {
        let id = member.friend?.id ?? "", busy = model.busy.contains(act == .request ? "request" : id)
        return Button {
            Task {
                guard let said = await model.friend(act, id: id, name: member.handle) else { return }
                router.say(said.text)
                router.reread() // la page dit elle-même où en est l'amitié
            }
        } label: { Label(title, kit: kit) }
            .buttonStyle(ActStyle(main: true, busy: busy)).disabled(busy)
    }
}

private struct CrownRows: View {
    let crowns: [ClubMember.Crown]
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        ForEach(crowns, id: \.url) { c in
            Button { router.go(c.url) } label: {
                HStack(spacing: T.s3) {
                    if size.isAccessibilitySize { EmptyView() } // très grand texte : la place va aux mots
                    else if let art = c.art { StickerArt(path: art, side: 64) }
                    else if let cafe = router.store.cafes.first(where: { $0.url.absoluteString.hasSuffix(c.url) }), cafe.photo != nil {
                        PrintedPhoto(cafe.photo, key: cafe.slug, width: 320, ratio: PhotoFrame.portrait).frame(width: 56, height: 70).padding(.vertical, T.s2)
                    }
                    NavRow(title: c.name, detail: "\(c.address), \(c.cityName)")
                }
            }
            .buttonStyle(PressStyle())
        }
    }
}

/// Mes couronnes : les cafés où je suis en tête des habitués. Lues sur ma page publique, la seule à les donner.
/// shortcut: un profil privé qui participe au classement peut porter une couronne sans la lire ici ; à lever quand le site la dira dans /api/me/.
struct CrownsView: View {
    @ObservedObject var model: MeModel
    @StateObject private var desk = Desk<ClubMember>()
    @EnvironmentObject private var router: AppRouter
    private var path: String? { model.me?.profileUrl.map { "/api" + $0.replacingOccurrences(of: "/fr/membres/", with: "/members/") } }
    var body: some View {
        MePage(screen: .crowns, title: "Mes couronnes", cut: "Mes\ncouronnes", parts: [.me], art: .tasseCouronnee) {
            MeData(part: .me, value: model.me, guest: "Connecte-toi pour retrouver tes couronnes.", model: model) { _ in
                if path == nil || desk.absent {
                    StateMessage(title: "Ton profil est privé", text: "Rends-le public pour lire tes couronnes ici.", pose: .locked) { Button("Ouvrir les réglages") { router.open(.settings) }.buttonStyle(ActStyle(main: true)) }.padding(.horizontal, -T.s4)
                } else if let crowns = desk.heard.value?.crowns {
                    if desk.heard.late { OfflineBanner(text: "\(Trouble.now.title). Ce que tu vois peut dater. Tire vers le bas pour réessayer.") }
                    if crowns.isEmpty {
                        StateMessage(title: "Pas encore de couronne", text: "Elle va au membre qui a le plus de visites confirmées dans un café.", pose: .empty) { EmptyView() }.padding(.horizontal, -T.s4)
                    } else {
                        MeGroup(note: crowns.count == 1 ? "Tu as le plus de visites confirmées dans ce café." : "Tu as le plus de visites confirmées dans ces \(crowns.count) cafés.") { CrownRows(crowns: crowns) }
                    }
                } else if desk.heard.shown == .failed { Unavailable(kept: "Rien n’est perdu.") { desk.retry() }.padding(.horizontal, -T.s4) } else { MeShape() }
            }
        }
        .task(id: [path, router.path.last == .me(.crowns), router.rereads] as [AnyHashable]) { if let path, router.path.last == .me(.crowns) { await desk.follow(path) } }
    }
}

private struct MemberVisas: View {
    let visas: [ClubMember.Visa]
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        MeGroup(title: "Villes") {
            ForEach(visas, id: \.slug) { v in
                HStack(spacing: T.s3) {
                    if let stamp = v.stamp { StickerArt(path: stamp, side: 64) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(v.name) · \(v.countryName)").font(.body.bold())
                        Text(plural(v.cafes, "café", "cafés") + (v.complete ? ", Local Legend" : "")).font(.subheadline).foregroundStyle(T.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(T.cobalt).padding(.vertical, T.s2).overlay(alignment: .bottom) { Hairline() }.accessibilityElement(children: .combine)
            }
        }
    }
}

/// Ses stickers, serrés comme sur une feuille. Ceux que le site rend publics, jamais d'autre.
private struct MemberStickers: View {
    let stickers: [ClubMember.Sticker]
    let open: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        MeGroup(title: "Stickers collés") {
            if stickers.count < 3, !size.isAccessibilitySize { few } else {
                StickerSheetLayout(rowGap: T.s4, gap: T.s2, calm: size.isAccessibilitySize) {
                    ForEach(stickers, id: \.id) { s in
                        Button { Haptic.choice(); open(slot(s)) } label: { piece(s) }.buttonStyle(PeelStyle()).accessibilityLabel(s.name).sheetSeed(s.id)
                    }
                }
                .padding(.top, T.s2)
            }
        }
    }
    /// Un ou deux : une planche flotterait. Chacun a sa ligne, en grand, avec ce qu'il récompense.
    private var few: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            ForEach(stickers, id: \.id) { s in
                Button { Haptic.choice(); open(slot(s)) } label: {
                    HStack(spacing: T.s4) {
                        StickerView(art: s.art, id: s.id, side: 132)
                        VStack(alignment: .leading, spacing: T.s1) {
                            PosterText(text: s.name, font: .bowlby(20))
                            Text(s.description).font(.subheadline)
                        }
                        .foregroundStyle(T.cobalt).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PeelStyle()).accessibilityElement(children: .ignore).accessibilityLabel(s.name).accessibilityAddTraits(.isButton)
            }
        }
        .padding(.top, T.s2)
    }
    private func piece(_ s: ClubMember.Sticker) -> some View {
        VStack(spacing: T.s1) {
            StickerView(art: s.art, id: s.id, side: StickerSheetLayout.side(s.id, base: 92))
            Text(s.name).font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: size.isAccessibilitySize ? 158 : 112)
    }
    private func slot(_ s: ClubMember.Sticker) -> Passport.Slot {
        .held(Passport.Sticker(id: s.id, name: s.name, text: s.description, family: s.family, art: s.art, seen: true, awardedOn: nil))
    }
}

/// Ses avis : le café, la phrase, le mois.
private struct MemberReviews: View {
    let reviews: [ClubMember.Review]
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        MeGroup(title: "Avis") {
            ForEach(reviews, id: \.id) { r in
                VStack(alignment: .leading, spacing: T.s1) {
                    Button { router.go(r.cafe.url) } label: {
                        HStack(spacing: T.s1) { Text(r.cafe.name.poster).font(.bowlby(19)).multilineTextAlignment(.leading); KitIcon(.chevronRight, size: 16) }
                            .foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle()).accessibilityLabel(r.cafe.name).accessibilityHint("Ouvre la fiche")
                    Text(r.body).font(.body).lineSpacing(3).foregroundStyle(T.cobalt)
                    Text("Visite confirmée · \(Jour.month(r.month) ?? r.month)").font(.footnote).foregroundStyle(T.muted)
                }
                .fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
            }
        }
    }
}
