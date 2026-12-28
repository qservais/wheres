import SwiftUI
import UIKit

/// Une photo de la fiche : ce qu'on montre en tête, ce qu'on agrandit, ce que VoiceOver en dit.
struct FichePhoto {
    var url: URL
    var others: [URL] = []
    var full: URL?
    var alt: String?
}

/// La galerie en tête de fiche : bord à bord jusqu'en haut de l'écran, on glisse d'une photo à l'autre, on touche pour l'ouvrir en grand.
struct Galerie: View {
    let photos: [FichePhoto]
    let name: String
    @Binding var page: Int
    @State private var open = false
    @Environment(\.dynamicTypeSize) private var size
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Color.clear.aspectRatio(size.isAccessibilitySize ? 2.3 : 1.8, contentMode: .fit) // très grand texte : le nom et l'ouverture passent devant
            .overlay {
                TabView(selection: $page) {
                    ForEach(Array(photos.enumerated()), id: \.offset) { i, photo in RemoteImage(url: photo.url, others: photo.others).tag(i) } // l'ordre est l'identité : une même photo peut revenir
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            .modifier(Lens(space: space, still: still))
            .contentShape(Rectangle()).onTapGesture { open = true }
            .task(id: page) { if page + 1 < photos.count { _ = await RemoteImage.load(photos[page + 1].url) } } // la suivante est prête avant le doigt
            // Un voile Crema en haut de la photo garde les commandes lisibles, clair ou sombre dessous : appuyé avant iOS 26, où le retour du
            // système est un chevron nu ; léger ensuite, pour éclairer le verre.
            .overlay(alignment: .top) {
                if Surface.plain || AppRouter.isV3 { LinearGradient(colors: [T.crema.opacity(Surface.plain ? 0.9 : 0.45), T.crema.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 120).allowsHitTesting(false) }
            }
            .overlay(alignment: .bottomLeading) { if photos.count > 1 { PhotoCount(page: page, count: photos.count).padding(T.s3).allowsHitTesting(false) } }
            .clipped().accessibilityHidden(true)
            // La photo passe sous la barre, son élément VoiceOver non : il la recouvrait, et le doigt posé sur « retour » lisait « Photos ».
            .overlay {
                Color.clear.accessibilityElement()
                    .accessibilityLabel(photos[min(page, photos.count - 1)].alt ?? "Photo de \(name)")
                    .accessibilityValue(photos.count > 1 ? "Photo \(page + 1) sur \(photos.count)" : "")
                    .accessibilityAddTraits([.isImage, .isButton]).accessibilityHint("Ouvre la photo en grand")
                    .accessibilityAction { open = true }
                    .accessibilityAdjustableAction { direction in
                        if direction == .increment, page < photos.count - 1 { page += 1 }
                        if direction == .decrement, page > 0 { page -= 1 }
                    }
                    .padding(.top, 120).allowsHitTesting(false)
            }
            .fullScreenCover(isPresented: $open) { Visionneuse(photos: photos, name: name, page: $page).covering().modifier(LensOpen(space: space, still: still)) }
            #if DEBUG
            .onReceive(AppRouter.shared.$anchor) { if $0 == "act:photo" { open = true } }
            #endif
    }
}

/// La photo grandit depuis la fiche et y revient, geste compris (iOS 18). Avant, ou avec « Réduire les animations » : l'arrivée du système.
private struct Lens: ViewModifier {
    let space: Namespace.ID, still: Bool
    func body(content: Content) -> some View { if #available(iOS 18.0, *), !still { content.matchedTransitionSource(id: "photo", in: space) } else { content } }
}
private struct LensOpen: ViewModifier {
    let space: Namespace.ID, still: Bool
    func body(content: Content) -> some View { if #available(iOS 18.0, *), !still { content.navigationTransition(.zoom(sourceID: "photo", in: space)) } else { content } }
}

struct PhotoCount: View {
    let page: Int, count: Int
    var body: some View {
        Text("\(page + 1) / \(count)").font(.footnote.bold().monospacedDigit()).foregroundStyle(T.crema)
            .padding(.horizontal, T.s3).padding(.vertical, 6).background(Capsule().fill(T.espresso.opacity(0.75))).dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// Les photos en plein écran : entières, on écarte les doigts ou on touche deux fois pour s'approcher.
private struct Visionneuse: View {
    let photos: [FichePhoto]
    let name: String
    @Binding var page: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TabView(selection: $page) {
            ForEach(Array(photos.enumerated()), id: \.offset) { i, photo in ZoomPhoto(photo: photo, alt: photo.alt ?? "Photo de \(name)").ignoresSafeArea().tag(i) }
        }
        .tabViewStyle(.page(indexDisplayMode: .never)).ignoresSafeArea()
        .background(T.espresso.ignoresSafeArea())
        .overlay(alignment: .top) {
            HStack {
                Button { dismiss() } label: { Image(systemName: "xmark").font(.body.bold()).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).background(Circle().fill(T.crema)).contentShape(Circle()) }
                    .buttonStyle(.plain).accessibilityLabel("Fermer")
                Spacer()
                if photos.count > 1 { PhotoCount(page: page, count: photos.count).accessibilityLabel("Photo \(page + 1) sur \(photos.count)") }
            }
            .padding(.horizontal, T.s4).padding(.top, T.s2).dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
        .statusBarHidden()
        .accessibilityAction(.escape) { dismiss() }
    }
}

private struct ZoomPhoto: UIViewRepresentable {
    let photo: FichePhoto
    let alt: String

    final class Zoom: UIScrollView, UIScrollViewDelegate {
        let picture = UIImageView()
        var load: Task<Void, Never>?
        override init(frame: CGRect) {
            super.init(frame: frame)
            delegate = self
            maximumZoomScale = 4; bouncesZoom = true
            showsHorizontalScrollIndicator = false; showsVerticalScrollIndicator = false; contentInsetAdjustmentBehavior = .never
            picture.contentMode = .scaleAspectFit; picture.isAccessibilityElement = true; picture.accessibilityTraits = .image
            addSubview(picture)
            let twice = UITapGestureRecognizer(target: self, action: #selector(closer)); twice.numberOfTapsRequired = 2
            addGestureRecognizer(twice)
        }
        required init?(coder: NSCoder) { fatalError("pas de storyboard") }
        deinit { load?.cancel() }
        override func layoutSubviews() {
            super.layoutSubviews()
            if zoomScale == 1, picture.frame.size != bounds.size { picture.frame = CGRect(origin: .zero, size: bounds.size); contentSize = bounds.size }
        }
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }
        @objc private func closer(_ tap: UITapGestureRecognizer) {
            let calm = UIAccessibility.isReduceMotionEnabled
            guard zoomScale == 1 else { return setZoomScale(1, animated: !calm) }
            let at = tap.location(in: picture), size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(to: CGRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height), animated: !calm)
        }
    }

    func makeUIView(context: Context) -> Zoom {
        let view = Zoom()
        view.picture.image = RemoteImage.known([photo.url] + photo.others) // celle de la fiche, tout de suite, puis l'originale
        view.picture.accessibilityLabel = alt
        view.load = Task { @MainActor [weak view] in
            for url in [photo.full, photo.url].compactMap({ $0 }) { if let image = await RemoteImage.load(url) { view?.picture.image = image; return } }
        }
        return view
    }
    func updateUIView(_ view: Zoom, context: Context) {}
}
