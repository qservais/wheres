import SwiftUI

/// Mes amis : ce qui attend une réponse, l'ajout par pseudo exact, le mois entre amis, puis chacun avec ses derniers cafés.
struct FriendsView: View {
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @State private var handle = ""
    @State private var answer: (ok: Bool, text: String)?
    /// Retirer ou bloquer se confirme : rien ne l'annule d'ici.
    @State private var asking: Asked?
    @FocusState private var typing: Bool
    private struct Asked { let act: FriendAct, id, name: String }

    var body: some View {
        MeStage(screen: .friends, title: "Mes amis", value: model.friends, tone: .praline, model: model) {
            SceneState(tone: .praline, title: "Un café,\nc’est mieux\nà deux", text: "Connecte-toi pour retrouver tes amis et leurs derniers cafés.", pose: .shareGuide) {
                Button("Me connecter") { Haptic.action(); router.signIn(from: .friends) }.buttonStyle(ActStyle(main: true))
            }
        } head: { _ in FriendsHead() } content: { all in
            if let all {
                if !all.incoming.isEmpty { incoming(all.incoming, sees: all.sees) }
                if !all.board.isEmpty, !all.friends.isEmpty { Board(rows: all.board).padding(.top, T.s5).padding(.bottom, T.s2) }
                MeColumn {
                    if !all.friends.isEmpty { friends(all) }
                    if all.friends.isEmpty, all.incoming.isEmpty { pair }
                    add(all)
                    if !all.outgoing.isEmpty { outgoing(all.outgoing) }
                    if all.incoming.isEmpty { VStack(alignment: .leading, spacing: T.s2) { promise; detail(all.sees) }.foregroundStyle(T.cobalt) }
                }
            } else { MeColumn { MeShape() } }
        }
        .alert(asking.map { $0.act == .block ? "Bloquer \($0.name)\u{00A0}?" : "Retirer \($0.name) de tes amis\u{00A0}?" } ?? "", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { a in
            Button(a.act == .block ? "Bloquer" : "Retirer", role: .destructive) { send(a.act, a.id, a.name) }
            Button("Annuler", role: .cancel) {}
        } message: { a in Text(a.act == .block ? "Ses demandes ne t’arriveront plus. Rien ne lui est dit." : "Rien ne lui est dit.") }
    }

    private func send(_ act: FriendAct, _ id: String, _ name: String) {
        Task { if let said = await model.friend(act, id: id, name: name) { router.say(said.text) } }
    }

    /// Quelqu'un attend ma réponse : une bande entière par demande, avant tout le reste.
    private func incoming(_ list: [Friends.Request], sees: String) -> some View {
        VStack(spacing: 0) {
            ForEach(list) { r in
                let first = r.id == list.first?.id
                VStack(alignment: .leading, spacing: T.s3) {
                    VStack(alignment: .leading, spacing: 6) {
                        asker(r)
                        Text("veut t’ajouter à ses amis").font(.body)
                    }
                    if first { promise } // lu avant d'accepter ; tout le détail est juste dessous
                    SideBySide(alignment: .center, gap: T.s2) {
                        Button("Accepter") { send(.accept, r.id, r.name) }.buttonStyle(SmallAct(main: true, on: .miel)).accessibilityLabel("Accepter \(r.name)")
                        Button("Refuser") { send(.drop, r.id, r.name) }.buttonStyle(SmallAct(on: .miel)).accessibilityLabel("Refuser \(r.name)")
                        more(r.name) { Button(role: .destructive) { asking = Asked(act: .block, id: r.id, name: r.name) } label: { Label("Bloquer", systemImage: "nosign") } }
                    }
                    .disabled(model.busy.contains(r.id))
                    if first { detail(sees) }
                }
                .foregroundStyle(T.cobalt).padding(.horizontal, T.s4).padding(.top, T.s4).padding(.bottom, first ? T.s1 : T.s4).frame(maxWidth: .infinity, alignment: .leading)
                .background(T.miel).overlay(alignment: .bottom) { if r.id != list.last?.id { PaperEdge() } }
            }
        }
        .background(alignment: .top) { if !model.failed.contains(.friends) { T.miel.frame(height: 20).offset(y: -10) } } // jusque sous la déchirure de la tête ; après une panne, sa phrase est entre les deux
    }
    @ViewBuilder private func asker(_ r: Friends.Request) -> some View {
        let name = PosterFit(r.name, tone: .miel, cap: size.isAccessibilitySize ? 48 : 30, slams: false)
        if let url = r.url { Button { router.visit(url) } label: { name.frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading) }.buttonStyle(PressStyle()).accessibilityHint("Ouvre sa page") } else { name }
    }

    /// Le consentement, en une phrase ; le texte entier du site, dessous.
    private var promise: some View { Text("Une fois amis, chacun voit les cafés tamponnés par l’autre, la semaine de ses derniers tampons et sa place au classement du mois entre amis.").font(.subheadline).fixedSize(horizontal: false, vertical: true) }
    private func detail(_ sees: String) -> some View {
        DisclosureGroup { Text(sees).font(.subheadline).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, T.s2) } label: { Text("Ce que chacun voit").font(.subheadline.weight(.semibold)) }
            .disclosureGroupStyle(Unfold())
    }
    /// Personne encore : deux cachets vides qui se touchent, à l'encre pâle comme « Ton premier tampon ».
    private var pair: some View {
        VStack(spacing: T.s2) {
            HStack(spacing: -T.s4) {
                CachetView(id: "premier-tampon", day: nil, side: 176, pale: true, core: .bean)
                CachetView(id: "cafe-a-deux", day: nil, side: 176, pale: true, core: .bean).padding(.top, T.s6)
            }
            .accessibilityHidden(true)
            Annotation("Tu prends un café\u{00A0}?")
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func add(_ all: Friends) -> some View {
        if all.handle == nil {
            MeGroup(title: "Ajouter un ami", note: "Tes amis te voient sous ton pseudo.") { Button("Choisir mon pseudo") { Haptic.action(); router.open(.identity) }.buttonStyle(ActStyle(main: all.incoming.isEmpty)).padding(.top, T.s2) }
        } else {
            MeGroup(title: "Ajouter un ami") {
                VStack(alignment: .leading, spacing: T.s3) {
                    Field(label: "Son pseudo exact", focused: typing) {
                        TextField("", text: $handle).focused($typing).submitLabel(.send).autocorrectionDisabled().textInputAutocapitalization(.never).onSubmit(request)
                            .onChange(of: handle) { if !$0.isEmpty { answer = nil } }
                    }
                    if let answer { Label(answer.text, kit: answer.ok ? .checkCircle : .error).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                    Button("Envoyer la demande") { request() }
                        .buttonStyle(ActStyle(main: all.incoming.isEmpty, busy: sending)).disabled(wanted.isEmpty || sending)
                        .accessibilityLabel(sending ? "Envoi de la demande" : "Envoyer la demande")
                    if let share = all.shareUrl { Partager(SitePath.url(share), .profil(all.handle ?? "")) { Label("Partager mon lien", kit: .share) }.buttonStyle(ActStyle()) }
                }
                .padding(.top, T.s2)
            }
        }
    }
    private var sending: Bool { model.busy.contains("request") }
    private var wanted: String { let t = handle.trimmingCharacters(in: .whitespaces).lowercased(); return t.hasPrefix("@") ? String(t.dropFirst()) : t }
    private func request() {
        let name = wanted
        guard !name.isEmpty else { return }
        typing = false; answer = nil
        Task {
            guard let said = await model.friend(.request, name: name) else { return }
            answer = said
            if said.ok { handle = "" }
            UIAccessibility.post(notification: .announcement, argument: said.text)
        }
    }

    private func outgoing(_ list: [Friends.Request]) -> some View {
        MeGroup(title: "Demandes envoyées") {
            ForEach(list) { r in
                HStack(spacing: T.s3) {
                    VStack(alignment: .leading, spacing: 2) { Text(r.name).font(.body.bold()); Text("En attente").font(.subheadline).foregroundStyle(T.muted) }
                        .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Annuler") { send(.drop, r.id, r.name) }.buttonStyle(SmallAct()).disabled(model.busy.contains(r.id)).accessibilityLabel("Annuler la demande à \(r.name)")
                }
                .padding(.vertical, T.s2).overlay(alignment: .bottom) { Hairline() }
            }
        }
    }

    /// Chacun : son nom en affiche, ce qu'il a tamponné, puis ses derniers cafés.
    private func friends(_ all: Friends) -> some View {
        MeGroup(title: "Amis", note: all.hidesVisits ? "Tu caches tes passages à tes amis\u{00A0}: tu ne vois pas les leurs non plus." : nil) {
            ForEach(all.friends) { f in
                VStack(alignment: .leading, spacing: T.s3) {
                    HStack(alignment: .top, spacing: T.s2) {
                        friend(f)
                        // le site ne bloque que l'auteur d'une demande reçue (blockRequester, src/domain/friends.ts)
                        more(f.name) { Button(role: .destructive) { asking = Asked(act: .drop, id: f.id, name: f.name) } label: { Label("Retirer de mes amis", systemImage: "person.badge.minus") } }
                            .disabled(model.busy.contains(f.id))
                    }
                    if size.isAccessibilitySize { ForEach(f.last, id: \.self) { stamp($0) } }
                    else if !f.last.isEmpty { Rangs(columns: 3, gap: T.s2) { ForEach(f.last, id: \.self) { stamp($0) } } }
                }
                .padding(.vertical, T.s4).overlay(alignment: .bottom) { Hairline() }
            }
        }
    }
    /// Le pseudo mène à la page publique, s'il y en a une.
    @ViewBuilder private func friend(_ f: Friends.Friend) -> some View {
        let said = VStack(alignment: .leading, spacing: 2) {
            PosterFit(f.name, cap: size.isAccessibilitySize ? 48 : 26, slams: false)
            if let n = f.cafes { Text(n < 2 ? "\(n) café tamponné" : "\(n) cafés tamponnés").font(.subheadline).foregroundStyle(T.muted) }
        }
        .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading)
        if let url = f.url { Button { router.visit(url) } label: { said }.buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityHint("Ouvre sa page") } else { said.accessibilityElement(children: .combine) }
    }

    /// Trois cachets par rang, dans les marges, jusqu'au plus petit écran.
    private static let stampSide: CGFloat = min(112, (UIScreen.main.bounds.width - T.s4 * 2 - T.s2 * 2) / 3)
    /// Un café où cet ami a un tampon : le cachet, le lieu, la semaine. Le jour n'est pas partagé : le grain est à sa place.
    private func stamp(_ seen: Friends.Seen) -> some View {
        Button { router.route(SitePath.url(seen.url), fromWeb: true) } label: {
            VStack(spacing: 2) {
                CachetView(id: seen.url, day: nil, side: Self.stampSide, core: .bean).padding(.bottom, T.s1).accessibilityHidden(true)
                Text(seen.name).font(.subheadline.bold()); Text(seen.week).font(.footnote).foregroundStyle(T.muted)
            }
            .foregroundStyle(T.cobalt).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
        }
        .buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityHint("Ouvre la fiche")
    }

    private func more<Items: View>(_ name: String, @ViewBuilder _ items: () -> Items) -> some View {
        Menu(content: items) { Image(systemName: "ellipsis").font(.body.bold()).dynamicTypeSize(...DynamicTypeSize.xxxLarge).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
            .accessibilityLabel("Autres actions pour \(name)")
    }
}

/// Deux grains sur le même plan, debout sur le titre.
private struct FriendsHead: View {
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Le dessin n'occupe que le milieu de son carré (de 19 à 81 %) : ses blancs se perdent, ses pieds s'arrêtent 10 au-dessus des capitales.
            if !size.isAccessibilitySize { GrainView(.shareGuide).frame(width: 150, height: 150).padding(.top, -26).padding(.bottom, -18).padding(.trailing, -T.s4).frame(maxWidth: .infinity, alignment: .trailing) }
            PosterFit("Mes amis", tone: .praline, cap: 66)
        }
        .padding(.top, size.isAccessibilitySize ? 76 : 10).padding(.horizontal, T.s4).padding(.bottom, T.s5 + 10).frame(maxWidth: .infinity, alignment: .leading)
        .background { Tone.praline.ground.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed("mes amis"))).ignoresSafeArea(edges: .top) }
        .topTitle()
    }
}

/// Le mois entre amis, en barres : leur longueur dit les cafés, le nombre les écrit. Le rang est celui du site, égalités comprises.
private struct Board: View {
    let rows: [Friends.Rank]
    @Environment(\.dynamicTypeSize) private var size
    /// La place du nombre, à droite de la plus longue.
    @ScaledMetric(relativeTo: .subheadline) private var room: CGFloat = 92

    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            InkHead("Ce mois-ci entre amis").padding(.horizontal, T.s4)
            VStack(alignment: .leading, spacing: 6) { ForEach(rows, id: \.name) { line($0) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var longest: CGFloat { max(150, UIScreen.main.bounds.width - room) }
    private var top: Int { max(1, rows.map(\.cafes).max() ?? 1) }
    private func length(_ r: Friends.Rank) -> CGFloat { max(150, longest * CGFloat(r.cafes) / CGFloat(top)) }
    /// Toi en Miel, comme au Classement : le Tomate ne dit que la panne.
    private func tone(_ r: Friends.Rank) -> Tone { r.me ? .miel : r.rank == 1 ? .cobalt : .praline }

    private func line(_ r: Friends.Rank) -> some View {
        let big = size.isAccessibilitySize, cafes = plural(r.cafes, "café", "cafés"), tone = tone(r)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: T.s3) {
                    Text("\(r.rank)").font(.section)
                    Text(r.me ? "Toi" : r.name).font(.body.weight(.semibold)).lineLimit(big ? nil : 2).minimumScaleFactor(0.8)
                }
                if big { Text(cafes).font(.body.bold()) }
            }
            .foregroundStyle(tone.ink).padding(.leading, T.s4).padding(.trailing, T.s2).padding(.vertical, 2)
            .frame(maxWidth: big ? .infinity : length(r), minHeight: T.tap, alignment: .leading).background(tone.ground)
            .unveil(from: .leading)
            if !big { Text(cafes).font(.subheadline.bold().monospacedDigit()).foregroundStyle(T.cobalt).fixedSize() }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Rang \(r.rank), \(r.me ? "toi" : r.name), \(cafes)")
    }
}

/// Mes contributions : ce que j'ai proposé, où ça en est, et la réponse de la rédaction.
struct ContributionsView: View {
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter
    @State private var asking: Contributions.Item?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        MeStage(screen: .contributions, title: "Mes contributions", value: model.contributions, tone: .miel, guestTone: .miel, model: model) {
            SceneState(tone: .miel, title: "Tes idées,\nnotre guide", text: "Connecte-toi pour suivre ce que tu as proposé.", pose: .message) {
                Button("Me connecter") { Haptic.action(); router.signIn(from: .contributions) }.buttonStyle(ActStyle(main: true))
            }
        } head: { mine in
            if let mine, mine.contributions.isEmpty { empty } else {
                Affiche(tone: .miel, title: "Mes\ncontributions", pose: .message, top: 76, side: 96, cap: 50) { Text("Toi seul vois cette page.").font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true).frame(minHeight: 64, alignment: .top) }.topTitle()
            }
        } content: { mine in
            if let mine {
                if !mine.contributions.isEmpty {
                    MeColumn {
                        ForEach(mine.groups, id: \.title) { g in MeGroup(title: g.title) { ForEach(g.items) { row($0) } } }
                        Button("Proposer un café") { router.visit(Self.propose) }.buttonStyle(ActStyle(main: true))
                    }
                }
            } else { MeColumn { MeShape() } }
        }
        .alert("Retirer cette proposition\u{00A0}?", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { c in
            Button("Retirer", role: .destructive) { Task { await model.withdraw(c) } }
            Button("Garder", role: .cancel) {}
        } message: { c in Text(c.name) }
    }
    private var empty: some View {
        SceneState(tone: .miel, title: "Une nouvelle\nadresse\nen tête\u{00A0}?", text: "Propose-la. On vérifie, puis on te répond ici.", pose: .discover) {
            Button("Proposer un café") { router.visit(Self.propose) }.buttonStyle(ActStyle(main: true))
        }
    }
    private static let propose = "/fr/contribuer/?type=new_place"

    private func row(_ c: Contributions.Item) -> some View {
        let day = Heure.date(c.day).map { Heure.day($0, now: Clock.now()) } ?? c.day
        let line = NavRow(title: c.name, kit: c.status == "accepted" ? .checkCircle : c.open ? .clock : .minus, detail: (c.saysStatus ? "\(c.statusLabel)\n" : "") + "\(c.kindLabel)\(size.isAccessibilitySize ? "\n" : " · ")\(day)", leads: c.url != nil, line: false)
        return VStack(alignment: .leading, spacing: 0) {
            if let url = c.url {
                Button { router.route(SitePath.url(url), fromWeb: true) } label: { line }.buttonStyle(PressStyle()).accessibilityHint("Ouvre la fiche")
            } else { line.accessibilityElement(children: .combine) }
            if c.message != nil || c.canWithdraw {
                VStack(alignment: .leading, spacing: T.s2) {
                    if let said = c.message { // la réponse de la rédaction, sur son bout de papier
                        (Text(said.title).bold() + Text(" " + said.body)).font(.subheadline).padding(T.s3).frame(maxWidth: .infinity, alignment: .leading).background(T.paperHi)
                    }
                    if c.canWithdraw { Button("Retirer") { asking = c }.buttonStyle(SmallAct()).disabled(model.busy.contains(c.id)).accessibilityLabel("Retirer \(c.name), \(c.kindLabel)") }
                }
                .padding(.leading, size.isAccessibilitySize ? 0 : DesignTokens.iconRow + T.s3).padding(.bottom, T.s3) // sous le nom, après le picto
            }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
    }
}
