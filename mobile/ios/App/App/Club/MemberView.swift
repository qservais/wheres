import SwiftUI

/// La page publique d'un membre, la mienne comprise : son rang, ses villes, ses stickers, ses cafés confirmés, ses avis. Et l'amitié, pour un membre connecté.
struct MemberView: View {
    let handle: String
    let active: Bool
    @StateObject private var desk = Desk<ClubMember>(open: true)
    @EnvironmentObject private var router: AppRouter
    @State private var slot: Passport.Slot?

    var body: some View {
        PageFrame(title: "Profil", active: active, read: { await desk.follow("/api/members/\(handle)/") }, compact: true) {
            DeskGate(desk: desk, absent: ("Page introuvable", "Ce profil est privé, ou ce pseudo n’existe pas.")) { member in
                MemberHead(member: member)
                MemberFriendship(member: member, model: router.mine)
                if !member.stickers.isEmpty { MemberStickers(stickers: member.stickers) { slot = $0 } }
                if !member.visas.isEmpty { MemberVisas(visas: member.visas) }
                if !member.crowns.isEmpty { MemberCrowns(crowns: member.crowns) }
                if !member.stamps.isEmpty { MemberStamps(stamps: member.stamps) }
                if !member.reviews.isEmpty { MemberReviews(reviews: member.reviews) }
                SiteRow(title: "Voir le classement", icon: "trophy", path: "/fr/classement/")
            }
        }
        .sheet(item: $slot) { StickerSheet(slot: $0).environmentObject(router) }
    }
}

private struct MemberHead: View {
    let member: ClubMember
    var body: some View {
        VStack(alignment: .leading, spacing: T.s1) {
            PosterText(text: member.handle, font: .poster).foregroundStyle(T.cobalt).accessibilityAddTraits(.isHeader)
            Text([member.rank.map { "Rang \($0)" }, plural(member.cafes, "café confirmé", "cafés confirmés"), plural(member.stickerCount, "sticker", "stickers")].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Ses cafés confirmés : les premiers, puis tous à la demande.
private struct MemberStamps: View {
    let stamps: [ClubMember.Stamp]
    @State private var all = false
    var body: some View {
        MeGroup(title: "Tampons", note: "Ses cafés confirmés sur place.") {
            ForEach(all || stamps.count <= 7 ? stamps : Array(stamps.prefix(5)), id: \.url) { SiteRow(title: $0.name, path: $0.url) }
            if !all, stamps.count > 7 { Button("Voir les \(stamps.count) cafés") { all = true }.buttonStyle(SmallAct()).padding(.top, T.s3) }
        }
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
                ShareLink(item: SitePath.url("/fr/membres/\(member.handle)/")) { Label("Partager mon lien", systemImage: "square.and.arrow.up") }.buttonStyle(ActStyle(main: true))
            case .some(.none):
                Text(member.sees).font(.subheadline).foregroundStyle(T.muted)
                act("Demander en ami", .request, main: true)
            case .out: Label("Demande envoyée, en attente", systemImage: "clock").font(.body.bold()).foregroundStyle(T.cobalt)
            case .in:
                Text("\(member.handle) te demande en ami. \(member.sees)").font(.body).foregroundStyle(T.cobalt)
                act("Accepter", .accept, main: true)
                SiteRow(title: "Voir mes demandes", icon: "person.2", path: "/fr/profil/amis/")
            case .friends: Label("Vous êtes amis", systemImage: "checkmark.circle.fill").font(.body.bold()).foregroundStyle(T.cobalt)
            case .blocked: SiteRow(title: "Tu as bloqué ce membre", icon: "nosign", detail: "Gérer dans les réglages", path: "/fr/profil/parametres/#bloques")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func act(_ title: String, _ act: FriendAct, main: Bool) -> some View {
        let id = member.friend?.id ?? "", busy = model.busy.contains(act == .request ? "request" : id)
        return Button {
            Task {
                guard let said = await model.friend(act, id: id, name: member.handle) else { return }
                router.say(said.text)
                router.reread() // la page dit elle-même où en est l'amitié
            }
        } label: { if busy { ProgressView().tint(T.cobalt).accessibilityLabel("Un instant") } else { Text(title) } }
            .buttonStyle(ActStyle(main: main)).disabled(busy)
    }
}

private struct MemberCrowns: View {
    let crowns: [ClubMember.Crown]
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        MeGroup(title: "Couronnes du comptoir") {
            ForEach(crowns, id: \.url) { c in
                Button { router.go(c.url) } label: {
                    HStack(spacing: T.s3) {
                        if let art = c.art { StickerArt(path: art, side: 48) }
                        NavRow(title: c.name, detail: "\(c.address), \(c.cityName)")
                    }
                }
                .buttonStyle(PressStyle())
            }
        }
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

private struct MemberStickers: View {
    let stickers: [ClubMember.Sticker]
    let open: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        MeGroup(title: "Stickers collés") {
            Rangs(columns: size.isAccessibilitySize ? 2 : 3, gap: T.s2, rowGap: T.s4) {
                ForEach(stickers, id: \.id) { s in
                    StickerCell(slot: .held(Passport.Sticker(id: s.id, name: s.name, text: s.description, family: s.family, art: s.art, seen: true, awardedOn: nil)), side: 88, open: open)
                }
            }
            .padding(.top, T.s2)
        }
    }
}

private struct MemberReviews: View {
    let reviews: [ClubMember.Review]
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        MeGroup(title: "Avis") {
            ForEach(reviews, id: \.id) { r in
                VStack(alignment: .leading, spacing: T.s1) {
                    Button { router.go(r.cafe.url) } label: {
                        HStack(spacing: T.s1) { Text(r.cafe.name).font(.body.bold()).multilineTextAlignment(.leading); Image(systemName: "chevron.right").font(.footnote.bold()).accessibilityHidden(true) }
                            .foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle()).accessibilityHint("Ouvre la fiche")
                    Text("Visite vérifiée · \(Jour.month(r.month) ?? r.month)").font(.footnote).foregroundStyle(T.muted)
                    Text(r.body).font(.body).foregroundStyle(T.cobalt)
                }
                .fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
            }
        }
    }
}
