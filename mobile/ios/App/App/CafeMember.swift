import SwiftUI
import UIKit

/// Cœur, signet et reprise d'une intention pour un café : une seule source, partagée par toutes les fiches ouvertes de ce café, dans tous les
/// onglets. Le site décide ; un état inconnu (nil) se relit avant tout envoi, il n'est jamais présumé.
@MainActor
final class CafeMember: ObservableObject {
    @Published var liked: Bool?
    @Published var likes: Int?
    @Published var favorite: Bool?
    /// Une requête est partie : le toucher suivant attend sa réponse (pas de double envoi).
    private var sending: Set<AppRouter.SiteAPI> = []
    private var likeEpoch = MemberState.Epoch(), favEpoch = MemberState.Epoch()
    private let route: CafeRoute
    private unowned let router: AppRouter

    init(route: CafeRoute, router: AppRouter) { self.route = route; self.router = router }

    /// Le membre a changé : ce qu'on savait était à lui, une réponse encore en route aussi.
    func forget() { likeEpoch.toggled(); favEpoch.toggled(); liked = nil; favorite = nil }

    private static let failed = "Impossible pour le moment. Réessaie."
    private var onScreen: Bool { router.shows(route) }

    /// Cœurs, le mien, signet et connexion, lus sur le site en un aller-retour. Une lecture partie avant une bascule n'écrase pas son
    /// résultat (MemberState.Epoch).
    @discardableResult func read() async -> Bool {
        guard let id = router.cafe(route)?.id else { return false }
        let (likeAt, favAt) = (likeEpoch.count, favEpoch.count)
        guard let state = await router.memberState(cafeId: id) else { return false }
        if let n = state.likes, likeEpoch.accepts(readStartedAt: likeAt) { likes = n; liked = state.liked }
        if state.signedIn != nil, favEpoch.accepts(readStartedAt: favAt) { favorite = state.favorite }
        return state.likes != nil
    }

    /// Interrupteur du site (POST /api/likes/), ouvert à tous. État inconnu : on le relit d'abord, pour ne pas retirer un cœur qu'on voulait
    /// donner. L'affichage change tout de suite ; la réponse le confirme, un refus l'annule, une réponse perdue le rend inconnu
    /// (MemberState.afterToggle) ; un échec se dit.
    func like(_ cafe: Cafe) {
        guard sending.insert(.like).inserted else { return }
        Task {
            defer { sending.remove(.like); Task { await read() } }
            if MemberState.heartTap(liked: liked) == .read {
                await read()
                if liked == nil { return router.say(Self.failed) }
            }
            likeEpoch.toggled()
            let was = (liked, likes), now = !(liked ?? false)
            Haptic.action()
            liked = now
            likes = likes.map { max(0, $0 + (now ? 1 : -1)) }
            let r = await router.toggle(.like, cafeId: cafe.id)
            likeEpoch.toggled() // une lecture partie pendant la bascule a pu lire l'état d'avant l'écriture
            liked = MemberState.afterToggle(status: r?.status, answer: r?.body["liked"] as? Bool, was: was.0)
            if r?.status == 200, liked != nil { likes = r?.body["count"] as? Int ?? likes } else { likes = was.1; router.say(Self.failed) }
        }
    }

    /// « À visiter » (POST /api/favorites/, réservé aux membres) : un invité va à la connexion, qui revient ici. Pour un membre, une seule
    /// bascule depuis un état connu ; inconnu, on le relit d'abord, et s'il le reste on ne touche à rien. `adding` : l'intention reprise après
    /// la connexion est d'ajouter ; déjà ajouté, rien ne part.
    func keep(_ cafe: Cafe, adding: Bool = false) {
        guard sending.insert(.favorite).inserted else { return }
        Task {
            defer { sending.remove(.favorite); Task { await read() } }
            if MemberState.bookmarkTap(signedIn: router.signedIn, favorite: favorite) == .read { await read() }
            switch MemberState.bookmarkTap(signedIn: router.signedIn, favorite: favorite) {
            case .read: return router.say(Self.failed)
            case .signIn: return onScreen ? router.signIn(for: cafe) : ()
            case .toggle: break
            }
            if adding, favorite == true { return }
            favEpoch.toggled()
            let was = favorite
            Haptic.action()
            favorite = !(favorite ?? false)
            let r = await router.toggle(.favorite, cafeId: cafe.id)
            favEpoch.toggled()
            favorite = MemberState.afterToggle(status: r?.status, answer: r?.body["favorite"] as? Bool, was: was)
            if r?.status == 200, let on = favorite {
                UIAccessibility.post(notification: .announcement, argument: on ? "Ajouté à « À visiter »" : "Retiré de « À visiter »")
            } else if r?.status == 401 {
                if onScreen { router.signIn(for: cafe) } // session perdue : la connexion, si cette fiche est toujours à l'écran
            } else {
                router.say(Self.failed)
            }
        }
    }

    /// Connecté pour ajouter ce café à « À visiter » : on attend que le site le sache, puis on fait ce qui était demandé. L'intention est
    /// prise avant l'envoi : deux fiches du même café l'attendent, une seule l'obtient.
    func resume() async {
        guard let wanted = router.wish, case .favorite(let cafe) = wanted, cafe.route == route else { return }
        while !Task.isCancelled, !onScreen || router.signedIn != true { try? await Task.sleep(nanoseconds: 300_000_000) }
        for _ in 0..<20 where !Task.isCancelled && favorite == nil { await read(); try? await Task.sleep(nanoseconds: 400_000_000) }
        guard !Task.isCancelled, onScreen, router.wish.take(wanted) else { return }
        keep(cafe, adding: true)
    }
}
