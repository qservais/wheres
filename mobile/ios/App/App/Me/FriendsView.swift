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
        MePage(screen: .friends, title: "Mes amis", parts: [.friends]) {
            MeData(part: .friends, value: model.friends, guest: "Connecte-toi pour retrouver tes amis et leurs derniers cafés.", model: model) { all in
                if !all.incoming.isEmpty { incoming(all.incoming, sees: all.sees) }
                if !all.friends.isEmpty { friends(all) }
                if all.friends.isEmpty, all.incoming.isEmpty { pair }
                add(all)
                if !all.outgoing.isEmpty { outgoing(all.outgoing) }
                if all.incoming.isEmpty { VStack(alignment: .leading, spacing: T.s2) { promise; detail(all.sees) }.foregroundStyle(T.cobalt) }
            }
        }
        .alert(asking.map { $0.act == .block ? "Bloquer \($0.name) ?" : "Retirer \($0.name) de tes amis ?" } ?? "", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { a in
            Button(a.act == .block ? "Bloquer" : "Retirer", role: .destructive) { send(a.act, a.id, a.name) }
            Button("Annuler", role: .cancel) {}
        } message: { a in Text(a.act == .block ? "Ses demandes ne t’arriveront plus. Rien ne lui est dit." : "Rien ne lui est dit.") }
    }

    private func send(_ act: FriendAct, _ id: String, _ name: String) {
        Task { if let said = await model.friend(act, id: id, name: name) { router.say(said.text) } }
    }

    private func incoming(_ list: [Friends.Request], sees: String) -> some View {
        MeGroup(title: "Demandes reçues") {
            ForEach(list) { r in
                let first = r.id == list.first?.id
                VStack(alignment: .leading, spacing: T.s2) {
                    if let url = r.url { name(r.name, url) } else { Text(r.name).font(.title3.bold()).fixedSize(horizontal: false, vertical: true) }
                    if first { promise } // lu avant d'accepter ; tout le détail est juste dessous
                    SideBySide(alignment: .center, gap: T.s2) {
                        Button("Accepter") { send(.accept, r.id, r.name) }.buttonStyle(SmallAct(main: true)).accessibilityLabel("Accepter \(r.name)")
                        Button("Refuser") { send(.drop, r.id, r.name) }.buttonStyle(SmallAct()).accessibilityLabel("Refuser \(r.name)")
                        more(r.name) { Button(role: .destructive) { asking = Asked(act: .block, id: r.id, name: r.name) } label: { Label("Bloquer", systemImage: "nosign") } }
                    }
                    .disabled(model.busy.contains(r.id))
                    if first { detail(sees) }
                }
                .foregroundStyle(T.cobalt).padding(.vertical, T.s2).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
            }
        }
    }

    /// Le consentement, en une phrase ; le texte entier du site, dessous.
    private var promise: some View { Text("Une fois amis, chacun voit les cafés tamponnés par l’autre, la semaine de ses derniers tampons et sa place au classement du mois entre amis.").font(.subheadline).fixedSize(horizontal: false, vertical: true) }
    private func detail(_ sees: String) -> some View {
        DisclosureGroup { Text(sees).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, T.s2) } label: { Text("Ce que chacun voit").font(.subheadline.weight(.semibold)) }
            .disclosureGroupStyle(Unfold())
    }
    /// Personne encore : deux cachets vides côte à côte, à l'encre pâle comme « Ton premier tampon ».
    private var pair: some View {
        HStack(spacing: T.s3) { CachetBare(id: "premier-tampon", side: 104, bean: true).rotationEffect(.degrees(-8)); CachetBare(id: "cafe-a-deux", side: 104, bean: true).rotationEffect(.degrees(8)) }
            .opacity(0.45).frame(maxWidth: .infinity)
    }

    @ViewBuilder private func add(_ all: Friends) -> some View {
        if all.handle == nil {
            MeGroup(title: "Ajouter un ami", note: "Tes amis te voient sous ton pseudo.") { Button("Choisir mon pseudo") { Haptic.action(); router.open(.identity) }.buttonStyle(ActStyle(main: true)).padding(.top, T.s2) }
        } else {
            MeGroup(title: "Ajouter un ami") {
                VStack(alignment: .leading, spacing: T.s3) {
                    TextField("", text: $handle, prompt: Text("Son pseudo exact").foregroundColor(T.muted))
                        .font(.body).foregroundStyle(T.cobalt).focused($typing).submitLabel(.send).autocorrectionDisabled().textInputAutocapitalization(.never).onSubmit(request)
                        .accessibilityLabel("Son pseudo exact").onChange(of: handle) { if !$0.isEmpty { answer = nil } }
                        .padding(.horizontal, T.s4).frame(minHeight: DesignTokens.fieldH).background(Capsule().fill(T.paperHi)).overlay(Capsule().strokeBorder(T.cobalt, lineWidth: typing ? 2 : T.stroke))
                    if let answer { Label(answer.text, systemImage: answer.ok ? "checkmark.circle" : "exclamationmark.circle").font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                    Button { request() } label: { if model.busy.contains("request") { ProgressView().tint(T.cobalt).accessibilityLabel("Envoi de la demande") } else { Text("Envoyer la demande") } }
                        .buttonStyle(ActStyle(main: all.incoming.isEmpty)).disabled(wanted.isEmpty || model.busy.contains("request"))
                    if let share = all.shareUrl { ShareLink(item: SitePath.url(share)) { Label("Partager mon lien", systemImage: "square.and.arrow.up") }.buttonStyle(ActStyle()) }
                }
                .padding(.top, T.s2)
            }
        }
    }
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

    @ViewBuilder private func friends(_ all: Friends) -> some View {
        if !all.board.isEmpty {
            MeGroup(title: "Ce mois-ci entre amis") {
                ForEach(all.board, id: \.name) { r in
                    RankLine(rank: r.rank, name: r.name, cafes: r.cafes, me: r.me)
                }
            }
        }
        MeGroup(title: "Amis", note: all.hidesVisits ? "Tu caches tes passages à tes amis\u{00A0}: tu ne vois pas les leurs non plus." : nil) {
            ForEach(all.friends) { f in
                VStack(alignment: .leading, spacing: T.s1) {
                    HStack(spacing: T.s2) {
                        name(f.name, f.url, detail: f.cafes.map { $0 < 2 ? "\($0) café tamponné" : "\($0) cafés tamponnés" })
                        // le site ne bloque que l'auteur d'une demande reçue (blockRequester, src/domain/friends.ts)
                        more(f.name) { Button(role: .destructive) { asking = Asked(act: .drop, id: f.id, name: f.name) } label: { Label("Retirer de mes amis", systemImage: "person.badge.minus") } }
                            .disabled(model.busy.contains(f.id))
                    }
                    if size.isAccessibilitySize { ForEach(f.last, id: \.self) { stamp($0) } }
                    else if !f.last.isEmpty { Rangs(columns: 3, gap: T.s2) { ForEach(f.last, id: \.self) { stamp($0) } }.padding(.bottom, T.s2) }
                }
                .padding(.vertical, T.s2).overlay(alignment: .bottom) { Hairline() }
            }
        }
    }

    /// Un café où cet ami a un tampon : le cachet, le lieu, la semaine. Le jour n'est pas partagé.
    private func stamp(_ seen: Friends.Seen) -> some View {
        Button { router.route(SitePath.url(seen.url), fromWeb: true) } label: {
            VStack(spacing: 2) {
                CachetBare(id: seen.url, side: 72, bean: true).padding(.bottom, T.s1)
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

    /// Le pseudo mène à la page publique, s'il y en a une.
    @ViewBuilder private func name(_ text: String, _ url: String?, detail: String? = nil) -> some View {
        if let url {
            Button { router.visit(url) } label: { NavRow(title: text, detail: detail, line: false) }.buttonStyle(PressStyle()).accessibilityHint("Ouvre sa page")
        } else { NavRow(title: text, detail: detail, leads: false, line: false) }
    }
}

/// Mes contributions : ce que j'ai proposé, où ça en est, et la réponse de la rédaction.
struct ContributionsView: View {
    @ObservedObject var model: MeModel
    @EnvironmentObject private var router: AppRouter
    @State private var asking: Contributions.Item?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        MePage(screen: .contributions, title: "Mes contributions", parts: [.contributions]) {
            MeData(part: .contributions, value: model.contributions, guest: "Connecte-toi pour suivre ce que tu as proposé.", model: model) { mine in
                if mine.contributions.isEmpty {
                    StateMessage(title: "Une nouvelle adresse en tête\u{00A0}?", text: "Propose-la. On vérifie, puis on te répond ici.", drawing: "Vide") {
                        Button("Proposer un café") { router.visit(Self.propose) }.buttonStyle(ActStyle(main: true))
                    }
                    .padding(.vertical, T.s4)
                } else {
                    Text("Toi seul vois cette page.").font(.subheadline).foregroundStyle(T.muted)
                    ForEach(mine.groups, id: \.title) { g in MeGroup(title: g.title) { ForEach(g.items) { row($0) } } }
                    Button("Proposer un café") { router.visit(Self.propose) }.buttonStyle(ActStyle())
                }
            }
        }
        .alert("Retirer cette proposition\u{00A0}?", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), presenting: asking) { c in
            Button("Retirer", role: .destructive) { Task { await model.withdraw(c) } }
            Button("Garder", role: .cancel) {}
        } message: { c in Text(c.name) }
    }
    private static let propose = "/fr/contribuer/?type=new_place"

    private func row(_ c: Contributions.Item) -> some View {
        let day = Heure.date(c.day).map { Heure.day($0, now: Clock.now()) } ?? c.day
        let line = NavRow(title: c.name, icon: c.status == "accepted" ? "checkmark.circle.fill" : c.open ? "clock" : "minus.circle", detail: (c.saysStatus ? "\(c.statusLabel)\n" : "") + "\(c.kindLabel) · \(day)", leads: c.url != nil, line: false)
        return VStack(alignment: .leading, spacing: 0) {
            if let url = c.url {
                Button { router.route(SitePath.url(url), fromWeb: true) } label: { line }.buttonStyle(PressStyle()).accessibilityHint("Ouvre la fiche")
            } else { line.accessibilityElement(children: .combine) }
            if c.message != nil || c.canWithdraw {
                VStack(alignment: .leading, spacing: T.s2) {
                    if let said = c.message { (Text(said.title).bold() + Text(" " + said.body)).font(.subheadline) }
                    if c.canWithdraw { Button("Retirer") { asking = c }.buttonStyle(SmallAct()).disabled(model.busy.contains(c.id)).accessibilityLabel("Retirer \(c.name), \(c.kindLabel)") }
                }
                .padding(.leading, size.isAccessibilitySize ? 0 : DesignTokens.iconRow + T.s3).padding(.bottom, T.s3) // sous le nom, après le picto
            }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
    }
}
