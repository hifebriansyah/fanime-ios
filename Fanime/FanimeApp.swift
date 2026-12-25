import SwiftUI

@main
struct FanimeApp: App {
    @UIApplicationDelegateAdaptor private var turns: Turns

    var body: some Scene {
        WindowGroup { Home().preferredColorScheme(.dark).tint(.brand) } // like the web page, which has one theme only
    }
}

/// The player is always wide on an iPhone, everything else turns with the phone.
final class Turns: NSObject, UIApplicationDelegate {
    private static var allowed: UIInterfaceOrientationMask = .allButUpsideDown

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .pad ? .all : Self.allowed
    }

    static func wide(_ wide: Bool) {
        guard UIDevice.current.userInterfaceIdiom == .phone, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        allowed = wide ? .landscape : .allButUpsideDown
        var top = scene.keyWindow?.rootViewController
        while let shown = top {
            shown.setNeedsUpdateOfSupportedInterfaceOrientations()
            top = shown.presentedViewController
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: wide ? .landscape : .portrait))
    }
}
