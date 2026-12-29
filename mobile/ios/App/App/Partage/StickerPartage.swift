import LinkPresentation
import Photos
import SwiftUI

// Sortir un sticker de l'app. Trois gestes, chacun sous son nom, jamais l'un pour l'autre :
//   « Partager l'image » : la feuille d'iOS, avec le fichier PNG. C'est par elle que passent Messages, Messenger, Instagram et les autres :
//     aucune ne prend de lot de stickers, et Instagram Stories demande un identifiant d'app Meta. L'app ne nomme donc aucune d'elles et n'annonce
//     aucune intégration ; ce que l'app d'en face fait du fond transparent ne se promet pas ici.
//   « Enregistrer » : le même fichier, dans Photos.
//   « Ajouter un lot » : plusieurs stickers d'un coup, dans WhatsApp. Le bouton n'existe que si WhatsApp est sur l'iPhone.

/// Deux boutons côte à côte : leur nom seul, sur une ligne, sans descendre sous 14 points.
private struct Twins: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { if on { content.labelStyle(.titleOnly).lineLimit(1).minimumScaleFactor(0.85) } else { content } }
}

/// Les gestes d'un sticker obtenu, sous son nom dans la page de détail : `StickerShareActions(sticker: sticker)`.
/// Se vérifie elle-même : un sticker que la collection du membre n'a pas, ou pas encore révélé, ne montre rien.
struct StickerShareActions: View {
    let sticker: Passport.Sticker
    @EnvironmentObject private var router: AppRouter
    var body: some View { StickerShareRow(id: sticker.id, passport: router.passport).id(sticker.id) } // un autre sticker : un autre état, « Dans Photos » ne le suit pas
}

private struct StickerShareRow: View {
    private enum Work { case share, save }
    private enum Trouble: Equatable { case drawing, refused, sheet, photos }

    let id: String
    @ObservedObject var passport: PassportModel
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase
    /// WhatsApp est sur l'iPhone : sans lui, pas de bouton de lot.
    @State private var lots = false
    @State private var work: Work?
    @State private var job: Task<Void, Never>?
    @State private var saved = false
    @State private var trouble: Trouble?
    @State private var packing = false

    private var big: Bool { size.isAccessibilitySize } // les boutons sont empilés : leur nom entier tient
    private var mine: StickerObtenu? { passport.obtained.first { $0.id == id } }

    var body: some View {
        if let mine {
            VStack(alignment: .leading, spacing: T.s3) {
                Button { share(mine) } label: { Label("Partager l’image", kit: .share) }
                    .buttonStyle(ActStyle(main: true, busy: work == .share)).disabled(work == .share).accessibilityHint("Ouvre la feuille de partage d’iOS")
                // Deux boutons jumeaux : sans picto et sur une ligne chacun, au même corps. Avec le picto, « Ajouter un lot » passait à la ligne.
                SideBySide(alignment: .center, gap: T.s2) {
                    // Seul sur sa ligne, il a la place de dire où va l'image.
                    Button { save(mine) } label: { Label(saved ? "Dans Photos" : big || !lots ? "Enregistrer dans Photos" : "Enregistrer", kit: saved ? .check : .photo) }
                        .buttonStyle(ActStyle(busy: work == .save)).disabled(work == .save)
                        .allowsHitTesting(!saved).accessibilityRemoveTraits(saved ? .isButton : []) // fait : un constat, pas un bouton éteint
                        .accessibilityLabel(saved ? "Enregistré dans Photos" : "Enregistrer dans Photos")
                    if lots {
                        Button { if work == nil { Haptic.choice(); packing = true } } label: { Label(big ? "Ajouter un lot à WhatsApp" : "Ajouter un lot", kit: .package) }
                            .buttonStyle(ActStyle()).accessibilityLabel("Ajouter un lot à WhatsApp").accessibilityHint("Montre le lot avant de l’envoyer")
                    }
                }
                .modifier(Twins(on: lots && !big))
                // Le bouton court ne dit pas où va le lot : la ligne le dit.
                if lots, !big { Text("Le lot réunit tes stickers pour WhatsApp.").font(.footnote).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true) }
                if let trouble { note(trouble).transition(.unveil(.top)) }
            }
            .animation(Motion.change, value: trouble).animation(Motion.change, value: saved)
            .sheet(isPresented: $packing) { WhatsAppPackView(passport: passport, first: mine, ready: lots).covering() }
            .onAppear { lots = WhatsApp.installed }
            .onChange(of: phase) { if $0 == .active { lots = WhatsApp.installed } } // installée, ou retirée, pendant qu'on était ailleurs
            .onDisappear { if work == .share { job?.cancel() } } // page fermée : la feuille d'iOS ne s'ouvre pas après coup ; un enregistrement demandé, lui, finit
            .onReceive(passport.$life.dropFirst()) { _ in packing = false; StickerSending.close() }
        }
    }

    private func note(_ trouble: Trouble) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Label(words(trouble), kit: .alert).font(.subheadline.weight(.semibold)).foregroundStyle(T.tomateText).fixedSize(horizontal: false, vertical: true)
            if trouble == .refused, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Ouvrir les réglages") { openURL(url) }.buttonStyle(ActStyle())
            }
        }
    }
    private func words(_ trouble: Trouble) -> String {
        switch trouble {
        case .drawing: "Le dessin n’a pas pu être chargé. Vérifie ta connexion, puis réessaie."
        case .refused: "L’app n’a pas le droit d’ajouter une image à Photos. Autorise-la dans les réglages, ou passe par «\u{00A0}Partager l’image\u{00A0}»."
        case .sheet: "Le partage ne s’est pas ouvert. Réessaie."
        case .photos: "Photos n’a pas gardé l’image. Vérifie qu’il reste de la place, puis réessaie."
        }
    }

    private func share(_ mine: StickerObtenu) {
        start(.share, mine) { png in StickerSending.open(mine, png: png) ? nil : .sheet }
    }
    private func save(_ mine: StickerObtenu) {
        guard !saved else { return }
        start(.save, mine) { png in
            switch await StickerAlbum.keep(png, name: mine.fileName) {
            case .kept: saved = true; Haptic.success(); say("Enregistré dans Photos"); return nil
            case .refused: return .refused
            case .failed: return .photos
            }
        }
    }
    /// Le dessin d'abord, puis le geste. Un autre membre entre-temps : plus rien ne part.
    private func start(_ kind: Work, _ mine: StickerObtenu, _ then: @escaping (Data) async -> Trouble?) {
        guard work == nil else { return }
        let life = passport.life
        work = kind; trouble = nil
        Haptic.action()
        job = Task {
            let png = await StickerImage.png(mine, from: passport)
            guard life == passport.life, !Task.isCancelled else { work = nil; return }
            trouble = if let png { await then(png) } else { .drawing }
            work = nil
            if let trouble { say(words(trouble)) }
        }
    }
    private func say(_ text: String) { UIAccessibility.post(notification: .announcement, argument: text) }
}

extension PassportModel {
    /// Ce qui a le droit de sortir : ce que la planche montre, et rien d'autre.
    var obtained: [StickerObtenu] { heard.value.map { StickerObtenu.collection($0, stuck: stickers) } ?? [] }
}

// MARK: La feuille d'iOS

/// Un fichier PNG et non une image en mémoire : AirDrop, Fichiers et Messages gardent alors la transparence et la taille.
@MainActor enum StickerSending {
    private static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("partage-sticker", isDirectory: true)
    private static weak var shown: UIActivityViewController?

    /// La copie prêtée à la feuille. Au lancement aussi : l'app a pu s'arrêter feuille ouverte.
    nonisolated static func drop() { try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appendingPathComponent("partage-sticker", isDirectory: true)) }
    static func close() { shown?.presentingViewController?.dismiss(animated: true); drop() }

    static func open(_ sticker: StickerObtenu, png: Data) -> Bool {
        drop()
        let file = folder.appendingPathComponent(sticker.fileName)
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil, (try? png.write(to: file, options: [.atomic, .completeFileProtection])) != nil,
              var top = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { drop(); return false }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let sheet = UIActivityViewController(activityItems: [StickerItem(file: file, title: sticker.publicName)], applicationActivities: nil)
        sheet.completionWithItemsHandler = { action, done, _, _ in if done || action == nil { Self.drop() } } // une action annulée laisse la feuille ouverte
        top.present(sheet, animated: true) // iOS pose la feuille un instant plus tard : la chercher ici ferait croire à un échec
        shown = sheet
        return true
    }
}

/// Le fichier, avec son titre et sa vignette en tête de feuille.
private final class StickerItem: NSObject, UIActivityItemSource {
    let file: URL, title: String
    init(file: URL, title: String) { self.file = file; self.title = title }
    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { file }
    func activityViewController(_ controller: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? { file }
    func activityViewController(_ controller: UIActivityViewController, subjectForActivityType type: UIActivity.ActivityType?) -> String { title }
    func activityViewControllerLinkMetadata(_ controller: UIActivityViewController) -> LPLinkMetadata? {
        let data = LPLinkMetadata()
        data.title = title
        data.imageProvider = NSItemProvider(contentsOf: file)
        data.iconProvider = NSItemProvider(contentsOf: file)
        return data
    }
}

// MARK: Photos

enum StickerAlbum {
    enum Answer { case kept, refused, failed }
    /// Le droit d'ajouter, jamais celui de lire. Le fichier entre tel quel dans Photos : une image en mémoire y perdrait son fond transparent.
    static func keep(_ png: Data, name: String) async -> Answer {
        let right = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard right == .authorized || right == .limited else { return .refused }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = name
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: png, options: options)
            }
            return .kept
        } catch { return .failed }
    }
}
