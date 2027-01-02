import SwiftUI
import UIKit
import CoreImage

/// Une photo de la fiche : ce qu'on montre en tête, ce qu'on agrandit, ce que VoiceOver en dit, à qui elle est.
struct FichePhoto {
    var url: URL
    var others: [URL] = []
    var full: URL?
    var alt: String?
    var thumb: URL?
    /// « @grain.liege (Instagram) » ; nil : personne à citer.
    var by: String?
    /// Le point focal du guide (`Cafe.Photo.focal`). nil : pas posé.
    var focal: UnitPoint?

    /// Pour un tirage ou la pellicule : la petite d'abord.
    var small: [URL] { [thumb].compactMap { $0 } + [url] + others }

    /// L'auteur et sa plateforme, comme « Sources et crédits » les écrit.
    static func credit(_ author: String?, _ platform: String?) -> String? {
        guard let author, !author.isEmpty else { return nil }
        guard let platform, !platform.isEmpty, platform != author else { return author }
        return "\(author) (\(platform.prefix(1).uppercased())\(platform.dropFirst()))"
    }
}

/// La photo en tête de fiche, bord à bord : on glisse de l'une à l'autre, on touche pour l'ouvrir en grand. Sans photo, le dessin du grain.
struct Galerie: View {
    let photos: [FichePhoto]
    let name: String, key: String
    let route: CafeRoute
    /// Fermé pour de bon : la photo passe en deux encres.
    let duo: Bool
    /// Où tombe la première photo dans la fenêtre, de haut en bas (HeroHeight.focus, qui rend le point focal quand il y en a un). De gauche à droite,
    /// et pour les suivantes : leur point focal, sinon le centre.
    var lead: CGFloat = 0.5
    @Binding var page: Int
    let space: Namespace.ID
    let look: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        if photos.isEmpty {
            PhotoFallback(key: key).accessibilityElement(children: .ignore).accessibilityLabel("Photo non disponible").accessibilityAddTraits(.isImage)
        } else { pages.overlay { spoken } }
    }

    private var pages: some View {
        TabView(selection: $page) {
            ForEach(Array(photos.enumerated()), id: \.offset) { i, photo in face(i, photo).clipped().tag(i) } // l'ordre est l'identité : une même photo peut revenir
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .modifier(Lens(space: space, still: still))
        .contentShape(Rectangle()).onTapGesture { look(page) }
        .task(id: [page, photos.count]) { if page + 1 < photos.count { _ = await RemoteImage.load(photos[page + 1].url) } } // la suivante est prête avant le doigt, y compris quand le détail arrive après la photo de la liste
        .clipped().accessibilityHidden(true)
    }
    @ViewBuilder private func face(_ i: Int, _ photo: FichePhoto) -> some View {
        if duo { DuoPhoto(photo: photo, key: key, quiet: i > 0) } else if i == 0 {
            PrintedPhoto(urls: [photo.url] + photo.others, key: key, focus: UnitPoint(x: photo.focal?.x ?? 0.5, y: lead), ratio: nil).landing(for: route, ready: page == 0)
        } else { PrintedPhoto(urls: [photo.url] + photo.others, key: key, focus: photo.focal ?? .center, ratio: nil).quiet() }
    }

    /// La photo passe sous le bouton retour, son élément VoiceOver non : il le recouvrait, et le doigt posé dessus lisait « Photos ».
    private var spoken: some View {
        Color.clear.accessibilityElement()
            .accessibilityLabel(photos[min(page, photos.count - 1)].alt ?? "Photo de \(name)")
            .accessibilityValue(photos.count > 1 ? "Photo \(page + 1) sur \(photos.count)" : "")
            .accessibilityAddTraits([.isImage, .isButton]).accessibilityHint("Ouvre la photo en grand")
            .accessibilityAction { look(page) }
            .accessibilityAdjustableAction { direction in
                if direction == .increment, page < photos.count - 1 { page += 1 }
                if direction == .decrement, page > 0 { page -= 1 }
            }
            .padding(.top, HeroHeight.bar).allowsHitTesting(false)
    }
}

/// Une photo tirée en Cobalt et Crema, comme une archive. Calculée une fois, hors du fil principal.
private struct DuoPhoto: View {
    let photo: FichePhoto, key: String, quiet: Bool
    @State private var image: UIImage?
    @State private var missing = false
    init(photo: FichePhoto, key: String, quiet: Bool) { self.photo = photo; self.key = key; self.quiet = quiet; _image = State(initialValue: Duotone.cache.object(forKey: photo.url as NSURL)) }
    var body: some View {
        Group { if missing { PhotoFallback(key: key) } else { PrintedPhoto(image: image, focus: photo.focal ?? .center, ratio: nil).quiet(quiet) } }
            .task(id: photo.url) {
                guard image == nil else { return }
                for url in [photo.url] + photo.others {
                    guard let plain = await RemoteImage.load(url) else { continue }
                    image = await Duotone.print(plain, for: photo.url) ?? plain
                    return
                }
                if !Task.isCancelled { missing = true }
            }
    }
}

private enum Duotone {
    static let cache = NSCache<NSURL, UIImage>()
    /// Les ombres prennent le Cobalt, les lumières le Crema.
    static func print(_ image: UIImage, for url: URL) async -> UIImage? {
        let dark = CIColor(color: UIColor(T.cobalt)), light = CIColor(color: UIColor(T.crema))
        let made = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let source = CIImage(image: image), let filter = CIFilter(name: "CIFalseColor") else { return nil }
            filter.setValue(source, forKey: kCIInputImageKey)
            filter.setValue(dark, forKey: "inputColor0"); filter.setValue(light, forKey: "inputColor1")
            guard let out = filter.outputImage, let drawn = CIContext().createCGImage(out, from: source.extent) else { return nil }
            return UIImage(cgImage: drawn)
        }.value
        if let made { cache.setObject(made, forKey: url as NSURL) }
        return made
    }
}

/// La photo grandit depuis la fiche et y revient, geste compris (iOS 18). Avant, ou avec « Réduire les animations » : l'arrivée du système.
private struct Lens: ViewModifier {
    let space: Namespace.ID, still: Bool
    func body(content: Content) -> some View { if #available(iOS 18.0, *), !still { content.matchedTransitionSource(id: "photo", in: space) } else { content } }
}
struct LensOpen: ViewModifier {
    let space: Namespace.ID, still: Bool
    func body(content: Content) -> some View { if #available(iOS 18.0, *), !still { content.navigationTransition(.zoom(sourceID: "photo", in: space)) } else { content } }
}

// MARK: En grand

/// Les photos en plein écran, sur une table Cobalt : la photo entière, son rang en affiche, son auteur, et la pellicule pour sauter à une autre.
/// On écarte les doigts ou on touche deux fois pour s'approcher, on tire vers le bas pour refermer.
struct Visionneuse: View {
    let photos: [FichePhoto]
    let name: String, key: String
    @Binding var page: Int
    /// Une photo est agrandie : tout le reste s'efface, sauf la croix.
    @State private var near = false
    @State private var pull: CGFloat = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var tall
    @Environment(\.accessibilityReduceMotion) private var still

    private var many: Bool { photos.count > 1 }
    private var now: Int { min(page, photos.count - 1) }
    /// Le système referme déjà le zoom en tirant vers le bas : on ne double pas son geste.
    private var pulls: Bool { if #available(iOS 18.0, *) { still } else { true } }

    var body: some View {
        GeometryReader { g in
            let lying = tall == .compact, strip = many && !lying
            let top = lying ? 8 : g.safeAreaInsets.top + 69, foot = lying ? 8 : g.safeAreaInsets.bottom + (strip ? 198 : 64)
            pages(UIEdgeInsets(top: top, left: 0, bottom: foot, right: 0)).offset(y: pull)
                .overlay(alignment: .top) { head }
                .overlay(alignment: .bottom) { if !lying { feet(strip).modifier(Aside(away: near, to: .bottom, still: still)) } }
        }
        .background(T.cobalt.ignoresSafeArea())
        .statusBarHidden()
        .accessibilityAction(.escape) { dismiss() }
        .onChange(of: page) { _ in near = false; Haptic.choice() }
    }

    private func pages(_ room: UIEdgeInsets) -> some View {
        TabView(selection: $page) {
            ForEach(Array(photos.enumerated()), id: \.offset) { i, photo in
                ZoomPhoto(photo: photo, alt: photo.alt ?? "Photo de \(name)", room: room, front: i == page, pulls: pulls, zoomed: { near = $0 }, pulled: pulled).ignoresSafeArea().tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never)).ignoresSafeArea()
    }
    private func pulled(_ y: CGFloat, _ speed: CGFloat?) {
        guard let speed else { pull = max(0, y); return }
        if y > 120 || speed > 900 { dismiss() } else { withAnimation(still ? nil : Motion.morph) { pull = 0 } }
    }

    private var head: some View {
        HStack(alignment: .top) {
            if many {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    ZStack { Text("\(now + 1)").font(.custom("BowlbyOne-Regular", fixedSize: 40)).id(now).transition(.inkRise) } // le rang s'imprime : un bord net monte
                    Text("/ \(photos.count)").font(.custom("BowlbyOne-Regular", fixedSize: 20))
                }
                .foregroundStyle(T.crema).animation(still ? nil : Motion.change, value: page).modifier(Aside(away: near, to: .top, still: still))
                .accessibilityElement(children: .ignore).accessibilityLabel("Photo \(now + 1) sur \(photos.count)")
            }
            Spacer()
            CloseCut { dismiss() } // l'autocollant Crema de 44, comme toute fermeture : opaque, il se lit aussi sur une photo approchée
        }
        .padding(.horizontal, T.s4).padding(.top, T.s2)
    }

    private func feet(_ strip: Bool) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            if let by = photos[now].by {
                Text("Photo de \(by)").font(.subheadline).foregroundStyle(T.crema).lineLimit(2).padding(.horizontal, T.s4).dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
            if strip { FilmStrip(photos: photos, key: key, page: $page) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, T.s4)
    }
}

/// Ce qui entoure la photo (rang, auteur, pellicule) se range derrière le bord de l'écran quand on s'approche, et en ressort : un bord net, pas une
/// disparition sèche. Rangé, il ne se touche plus et ne se lit plus. Avec « Réduire les animations » : là, ou pas là.
private struct Aside: ViewModifier {
    let away: Bool, to: Edge, still: Bool
    func body(content: Content) -> some View {
        content.modifier(Unveil(p: away ? 0 : 1, from: to)).animation(still ? nil : Motion.change, value: away)
            .allowsHitTesting(!away).accessibilityHidden(away)
    }
}

/// La pellicule : chaque photo à son vrai format, celle qu'on regarde monte et se cerne de Miel.
private struct FilmStrip: View {
    let photos: [FichePhoto], key: String
    @Binding var page: Int
    @Environment(\.accessibilityReduceMotion) private var still
    private static let height: CGFloat = 104, lift: CGFloat = 12
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .bottom, spacing: 9) {
                    ForEach(Array(photos.enumerated()), id: \.offset) { i, photo in frame(i, photo).id(i) }
                }
                .padding(.horizontal, T.s4).padding(.top, Self.lift + 4)
            }
            .frame(height: Self.height + Self.lift + 4)
            .onAppear { proxy.scrollTo(page, anchor: .center) }
            .onChange(of: page) { to in withAnimation(still ? nil : Motion.change) { proxy.scrollTo(to, anchor: .center) } }
        }
    }
    private func frame(_ i: Int, _ photo: FichePhoto) -> some View {
        let on = i == page
        return Button { withAnimation(still ? nil : Motion.page) { page = i } } label: {
            PrintedPhoto(urls: photo.small, key: key, focus: photo.focal ?? .center, ratio: nil).frame(width: Self.width(photo), height: Self.height).clipped()
                .overlay { if on { Rectangle().strokeBorder(T.miel, lineWidth: 4) } }
                .offset(y: on ? -Self.lift : 0).animation(still ? nil : Motion.change, value: on).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityLabel("Photo \(i + 1) sur \(photos.count)").accessibilityAddTraits(on ? .isSelected : [])
    }
    private static func width(_ photo: FichePhoto) -> CGFloat {
        let shape = photo.small.lazy.compactMap { PhotoShapes.ratio(for: $0) }.first ?? PhotoShapes.portrait
        return min(156, max(59, height * shape))
    }
}

private struct ZoomPhoto: UIViewRepresentable {
    let photo: FichePhoto
    let alt: String
    /// La place de la photo entière, entre le compteur et la pellicule. Agrandie, elle prend tout l'écran.
    let room: UIEdgeInsets
    /// Celle qu'on regarde. Quittée, elle redevient entière.
    let front: Bool
    let pulls: Bool
    let zoomed: (Bool) -> Void
    /// Tirée vers le bas : de combien, puis la vitesse quand le doigt se lève.
    let pulled: (CGFloat, CGFloat?) -> Void

    final class Zoom: UIScrollView, UIScrollViewDelegate {
        /// Ce qui s'agrandit : la photo et ses marges, d'un bloc.
        let sheet = UIView()
        let picture = UIImageView()
        var room = UIEdgeInsets.zero { didSet { if room != oldValue { setNeedsLayout() } } }
        var zoomed: (Bool) -> Void = { _ in }, pulled: (CGFloat, CGFloat?) -> Void = { _, _ in }
        private var near = false
        let tug = UIPanGestureRecognizer()
        var load: Task<Void, Never>?
        override init(frame: CGRect) {
            super.init(frame: frame)
            delegate = self
            maximumZoomScale = 4; bouncesZoom = true
            showsHorizontalScrollIndicator = false; showsVerticalScrollIndicator = false; contentInsetAdjustmentBehavior = .never
            picture.contentMode = .scaleAspectFit; picture.isAccessibilityElement = true; picture.accessibilityTraits = .image
            sheet.addSubview(picture); addSubview(sheet)
            let twice = UITapGestureRecognizer(target: self, action: #selector(closer)); twice.numberOfTapsRequired = 2
            addGestureRecognizer(twice)
            tug.addTarget(self, action: #selector(tugged)); tug.maximumNumberOfTouches = 1
            addGestureRecognizer(tug)
        }
        required init?(coder: NSCoder) { fatalError("pas de storyboard") }
        deinit { load?.cancel() }
        override func layoutSubviews() {
            super.layoutSubviews()
            guard zoomScale == 1 else { return }
            if sheet.frame.size != bounds.size { sheet.frame = CGRect(origin: .zero, size: bounds.size); contentSize = bounds.size }
            let place = sheet.bounds.inset(by: room)
            if picture.frame != place { picture.frame = place }
        }
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { sheet }
        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            guard near != (zoomScale > 1.02) else { return }
            near.toggle(); zoomed(near)
        }
        /// On ne tire que la photo entière, et franchement vers le bas : le reste est au défilement.
        override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard gesture === tug else { return super.gestureRecognizerShouldBegin(gesture) }
            let speed = tug.velocity(in: self)
            return zoomScale <= 1 && speed.y > 0 && speed.y > abs(speed.x) * 1.5
        }
        @objc private func tugged() {
            let y = tug.translation(in: window).y
            switch tug.state {
            case .began, .changed: pulled(y, nil)
            case .ended: pulled(y, tug.velocity(in: window).y)
            case .cancelled, .failed: pulled(0, 0)
            default: break
            }
        }
        @objc private func closer(_ tap: UITapGestureRecognizer) {
            let calm = UIAccessibility.isReduceMotionEnabled
            guard zoomScale == 1 else { return setZoomScale(1, animated: !calm) }
            let at = tap.location(in: sheet), size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(to: CGRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height), animated: !calm)
        }
    }

    func makeUIView(context: Context) -> Zoom {
        let view = Zoom()
        view.picture.image = RemoteImage.known([photo.url] + photo.others) // celle de la fiche, tout de suite, puis l'originale
        view.picture.accessibilityLabel = alt
        view.tug.isEnabled = pulls
        view.load = Task { @MainActor [weak view] in
            for url in [photo.full, photo.url].compactMap({ $0 }) { if let image = await RemoteImage.load(url) { view?.picture.image = image; return } }
        }
        return view
    }
    func updateUIView(_ view: Zoom, context: Context) {
        view.room = room; view.zoomed = zoomed; view.pulled = pulled
        if !front, view.zoomScale != 1 { DispatchQueue.main.async { view.setZoomScale(1, animated: false) } }
    }
}
