import SwiftUI
import Capacitor

public struct CapacitorView: UIViewControllerRepresentable {
    public func makeUIViewController(context: Context) -> CAPBridgeViewController {
        AppViewController()
    }

    public func updateUIViewController(_ vc: CAPBridgeViewController, context: Context) {}
}

// Glisser depuis le bord gauche pour revenir en arrière, comme dans Safari : le site est fait de vraies pages.
final class AppViewController: CAPBridgeViewController {
    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(NearbyPlugin())
        bridge?.registerPluginInstance(SignInPlugin())
        bridge?.registerPluginInstance(StickersPlugin())
        webView?.allowsBackForwardNavigationGestures = true
    }
}
