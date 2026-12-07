import SwiftUI
import UIKit

@main
struct WalkApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appDelegate.model)
                .preferredColorScheme(.light)
        }
    }
}

/// Owns the model so the HealthKit observer can be registered at launch: background delivery
/// relaunches the app without a UI, and the observer must exist before `didFinishLaunching` returns.
final class AppDelegate: NSObject, UIApplicationDelegate {
    let model = AppModel()

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        model.didFinishLaunching()
        return true
    }
}
