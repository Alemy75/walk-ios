import SwiftUI

/// Integrates scroll distance and gait phase so speed changes never cause jumps.
final class MotionClock {
    private var last: Double?
    private(set) var distance: Double = 0
    private(set) var phase: Double = 0
    private var speed: Double = 0
    private var frequency: Double = 0

    func advance(to now: Double, mood: WolfMood) {
        let dt = min(max(now - (last ?? now), 0), 0.1)
        last = now
        // Ease towards the target so the scene accelerates / brakes smoothly.
        let k = min(dt * 3, 1)
        speed += (mood.sceneSpeed - speed) * k
        frequency += (mood.gaitFrequency - frequency) * k
        distance += speed * dt
        phase += frequency * dt * 2 * .pi
    }
}

/// The wolf alone (wardrobe preview, onboarding). Single replacement point for future sprite art.
struct WolfView: View {
    var mood: WolfMood
    var outfit: Equipped
    var animated = true
    @State private var clock = MotionClock()

    var body: some View {
        TimelineView(.animation(paused: !animated)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                clock.advance(to: t, mood: mood)
                WolfArt.draw(in: ctx, size: size, mood: mood, phase: clock.phase, time: t, outfit: outfit)
            }
        }
        .aspectRatio(WolfArt.space.width / WolfArt.space.height, contentMode: .fit)
        .accessibilityLabel(mood.caption)
    }
}

/// Full home scene: parallax background + wolf, sharing one clock.
struct HomeSceneView: View {
    var mood: WolfMood
    var outfit: Equipped
    var wolfWidth: CGFloat
    /// `timeIntervalSinceReferenceDate` when the wolf was tapped (hop animation).
    var jumpStartedAt: Double?
    @State private var clock = MotionClock()

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let hour = Calendar.current.component(.hour, from: tl.date)
            Canvas { ctx, size in
                clock.advance(to: t, mood: mood)
                SceneArt.draw(in: ctx, size: size, distance: clock.distance, time: t, hour: hour)

                let wolfSize = CGSize(width: wolfWidth, height: wolfWidth * WolfArt.space.height / WolfArt.space.width)
                let groundY = size.height * SceneArt.groundFraction
                let feetInset = (WolfArt.space.height - WolfArt.groundY) * wolfWidth / WolfArt.space.width
                let jump = jumpStartedAt.map { min(max((t - $0) / 0.5, 0), 1) } ?? 1
                let hop = CGFloat(sin(jump * .pi) * 40)
                var w = ctx
                w.translateBy(x: (size.width - wolfSize.width) / 2, y: groundY - wolfSize.height + feetInset + 8 - hop)
                // Soft shadow
                let shadowW = wolfSize.width * (mood == .sleeping ? 0.6 : 0.5) * (1 - hop / 120)
                ctx.fill(Path(ellipseIn: CGRect(x: (size.width - shadowW) / 2, y: groundY + 2, width: shadowW, height: 12)), with: .color(.black.opacity(0.14)))
                WolfArt.draw(in: w, size: wolfSize, mood: mood, phase: clock.phase, time: t, outfit: outfit)
            }
        }
        .ignoresSafeArea()
    }
}

/// Round wolf portrait with the equipped hat (leaderboards, friends).
struct WolfAvatarView: View {
    var equipped: Equipped
    var size: CGFloat = 40
    var highlighted = false

    var body: some View {
        Canvas { ctx, sz in
            WolfArt.drawAvatar(in: ctx, size: sz, hat: equipped.head)
        }
        .frame(width: size, height: size)
        .background(Circle().fill(highlighted ? Palette.accent.opacity(0.18) : Color(hex: 0xE9EEF5)))
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

struct ItemIconView: View {
    let item: Item
    var body: some View {
        TimelineView(.animation(paused: item.id != "shoes_rocket")) { tl in
            Canvas { ctx, size in
                ItemArt.drawIcon(item, in: ctx, size: size, time: tl.date.timeIntervalSinceReferenceDate)
            }
        }
        .accessibilityLabel(item.name)
    }
}

#Preview("Moods") {
    VStack {
        ForEach(WolfMood.allCases) { m in
            WolfView(mood: m, outfit: Equipped(head: "head_cap", shirt: "shirt_striped", shoes: "shoes_runners")).frame(height: 150)
        }
    }
}
