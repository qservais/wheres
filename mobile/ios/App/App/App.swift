import SwiftUI
import Capacitor

@main
struct CapacitorApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    init() { if AppRouter.isNative { Font.registerHouse() } }

    var body: some Scene {
        WindowGroup {
            // Explorer et la fiche café sont natifs (NativeRoot) ; `WCNativeExplorer` à faux rend la webview seule, comme avant.
            Group {
                if AppRouter.isV3 { ShellView() } else if AppRouter.isNative { NativeRoot() } else { CapacitorView().ignoresSafeArea() }
            }
            .task { Debug.start() } // outils de vérification, sans effet hors debug
            .onOpenURL { url in
                AppRouter.open(url)
            }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if AppRouter.isNative, let url = activity.webpageURL { AppRouter.open(url) } else { SceneDelegateProxy.shared.handle(userActivity: activity) }
            }
        }
    }
}
