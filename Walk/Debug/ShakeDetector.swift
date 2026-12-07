#if DEBUG
import SwiftUI
import UIKit

extension Notification.Name {
    static let deviceDidShake = Notification.Name("walk.debug.deviceDidShake")
}

/// Shake (simulator: Device → Shake) opens the debug menu.
extension UIWindow {
    override open func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
        super.motionEnded(motion, with: event)
    }
}

extension View {
    func onShake(perform action: @escaping () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in action() }
    }
}
#endif
