import SwiftUI

// Placeholder vector wolf in a cute cartoon style: big expressive head, walks on two legs.
// Drawn in a fixed "wolf space" of 200×240 pt, ground at y = 230, facing right (¾ view).
// Public entry points: `WolfArt.draw(in:size:mood:phase:time:outfit:)` and `WolfArt.drawAvatar`.
// Replace this file (and ItemArt) with sprite / frame animation later.

enum EyeStyle { case open, happy, closed, sad }
enum BrowStyle { case soft, sad, determined }
enum MouthStyle { case smile, grin, frown, snore }

struct Limb {
    var anchor: CGPoint
    var angle: Double // degrees; 0 = straight down, negative swings forward (right)
    var length: CGFloat
}

struct WolfPose {
    var pivot: CGPoint            // hips; upper body leans around it
    var lean: Double
    var torso: CGPoint
    var torsoRotation: Double
    var head: CGPoint
    var headTilt: Double
    var earBack: Double
    var earFront: Double
    var eyes: EyeStyle
    var brows: BrowStyle
    var mouth: MouthStyle
    var look: CGVector
    var farArm: Limb, nearArm: Limb
    var farLeg: Limb, nearLeg: Limb
    var tailBase: CGPoint
    var tailAngle: Double
    var tear = false
    var bubble = false
    var zzz = false
    var speedLines = false
    var sitting = false
}

enum WolfArt {
    static let space = CGSize(width: 200, height: 270)
    /// Headroom above the pose coordinates (ears, tall hats).
    private static let headroom: CGFloat = 30
    static let groundY: CGFloat = 230 + headroom

    // MARK: - Colours

    private static let fur = Color(hex: 0x8F9BB3)
    private static let furShade = Color(hex: 0x76829B)
    private static let furFar = Color(hex: 0x6C7790)
    private static let cream = Color(hex: 0xF1EEE8)
    private static let line = Color(hex: 0x3C4257)
    private static let innerEar = Color(hex: 0xF2A7B5)
    private static let blush = Color(hex: 0xFF8FA3)

    // MARK: - Poses

    static func pose(mood: WolfMood, phase p: Double, time t: Double) -> WolfPose {
        let blink = t.truncatingRemainder(dividingBy: 3.8) < 0.14
        switch mood {
        case .walking, .running:
            let run = mood == .running
            let bob = CGFloat(abs(cos(p)) * (run ? 7 : 3))
            let legAmp = run ? 46.0 : 24.0
            let armAmp = run ? 62.0 : 30.0
            let s = sin(p)
            return WolfPose(
                pivot: CGPoint(x: 100, y: 178),
                lean: run ? 12 : 0,
                torso: CGPoint(x: 100, y: 150 - bob),
                torsoRotation: run ? 0 : sin(p * 2) * 1.5,
                head: CGPoint(x: 103, y: 80 - bob * 1.3),
                headTilt: run ? 6 : sin(p) * 2.5,
                earBack: run ? -42 : -12 + sin(t * 2.3) * 3,
                earFront: run ? -30 : 8 + sin(t * 2.1 + 1) * 3,
                eyes: run ? .happy : (blink ? .closed : .open),
                brows: run ? .determined : .soft,
                mouth: run ? .grin : .smile,
                look: CGVector(dx: 3, dy: run ? 0 : -1),
                farArm: Limb(anchor: CGPoint(x: 86, y: 128 - bob), angle: -s * armAmp, length: 32),
                nearArm: Limb(anchor: CGPoint(x: 115, y: 130 - bob), angle: s * armAmp, length: 32),
                farLeg: Limb(anchor: CGPoint(x: 92, y: 176), angle: s * legAmp, length: 44),
                nearLeg: Limb(anchor: CGPoint(x: 108, y: 176), angle: -s * legAmp, length: 44),
                tailBase: CGPoint(x: 78, y: 172 - bob),
                tailAngle: run ? -38 + sin(p * 2) * 6 : sin(t * 5) * 9,
                speedLines: run
            )

        case .sad:
            let breath = CGFloat(sin(t * 1.5))
            return WolfPose(
                pivot: CGPoint(x: 100, y: 214),
                lean: 0,
                torso: CGPoint(x: 98, y: 190 - breath),
                torsoRotation: -4,
                head: CGPoint(x: 103, y: 122 + breath * 1.5),
                headTilt: 9,
                earBack: -58,
                earFront: 52,
                eyes: blink ? .closed : .sad,
                brows: .sad,
                mouth: .frown,
                look: CGVector(dx: 2, dy: 4),
                farArm: Limb(anchor: CGPoint(x: 85, y: 167), angle: -12, length: 30),
                nearArm: Limb(anchor: CGPoint(x: 113, y: 169), angle: -24, length: 30),
                farLeg: Limb(anchor: CGPoint(x: 92, y: 214), angle: -76, length: 32),
                nearLeg: Limb(anchor: CGPoint(x: 108, y: 216), angle: -86, length: 34),
                tailBase: CGPoint(x: 80, y: 220),
                tailAngle: -38 + sin(t * 0.7) * 2,
                tear: true,
                sitting: true
            )

        case .sleeping:
            let breath = CGFloat(sin(t * 1.2))
            return WolfPose(
                pivot: CGPoint(x: 100, y: 214),
                lean: 0,
                torso: CGPoint(x: 98, y: 190 - breath),
                torsoRotation: -2,
                head: CGPoint(x: 98, y: 124 + breath * 2),
                headTilt: -13,
                earBack: -30,
                earFront: 26,
                eyes: .closed,
                brows: .soft,
                mouth: .snore,
                look: .zero,
                farArm: Limb(anchor: CGPoint(x: 85, y: 168), angle: 6, length: 30),
                nearArm: Limb(anchor: CGPoint(x: 113, y: 170), angle: -6, length: 30),
                farLeg: Limb(anchor: CGPoint(x: 92, y: 214), angle: -72, length: 32),
                nearLeg: Limb(anchor: CGPoint(x: 108, y: 216), angle: -84, length: 34),
                tailBase: CGPoint(x: 80, y: 220),
                tailAngle: -40,
                bubble: true,
                zzz: true,
                sitting: true
            )
        }
    }

    // MARK: - Drawing

    /// Draws the wolf fitted into `size`, feet on the bottom edge.
    static func draw(in ctx: GraphicsContext, size: CGSize, mood: WolfMood, phase: Double, time: Double, outfit: Equipped) {
        var c = ctx
        let s = min(size.width / space.width, size.height / space.height)
        c.translateBy(x: (size.width - space.width * s) / 2, y: size.height - space.height * s)
        c.scaleBy(x: s, y: s)
        c.translateBy(x: 0, y: headroom)
        draw(pose: pose(mood: mood, phase: phase, time: time), in: c, time: time, outfit: outfit)
    }

    static func draw(pose: WolfPose, in ctx: GraphicsContext, time: Double, outfit: Equipped) {
        var upper = ctx
        upper.translateBy(x: pose.pivot.x, y: pose.pivot.y)
        upper.rotate(by: .degrees(pose.lean))
        upper.translateBy(x: -pose.pivot.x, y: -pose.pivot.y)

        if pose.speedLines { drawSpeedLines(in: ctx, time: time) }
        drawTail(pose, in: upper)
        drawLeg(pose.farLeg, far: true, in: ctx, shoe: outfit.shoes, time: time)
        drawArm(pose.farArm, far: true, in: upper, shirt: outfit.shirt)
        drawTorso(pose, in: upper, shirt: outfit.shirt)
        drawLeg(pose.nearLeg, far: false, in: ctx, shoe: outfit.shoes, time: time)
        drawArm(pose.nearArm, far: false, in: upper, shirt: outfit.shirt)

        var head = upper
        head.translateBy(x: pose.head.x, y: pose.head.y)
        head.rotate(by: .degrees(pose.headTilt))
        drawHead(pose, in: head, time: time, hat: outfit.head)

        if pose.zzz { drawZzz(in: ctx, at: CGPoint(x: 150, y: 72), time: time) }
    }

    /// Head-only portrait centred in `size` (leaderboards, friends).
    static func drawAvatar(in ctx: GraphicsContext, size: CGSize, hat: String?) {
        var c = ctx
        let s = min(size.width, size.height) / 150
        c.translateBy(x: size.width / 2 - 4 * s, y: size.height / 2 + 24 * s)
        c.scaleBy(x: s, y: s)
        var p = pose(mood: .walking, phase: 0, time: 1)
        p.look = CGVector(dx: 1, dy: 0)
        p.earBack = -12
        p.earFront = 8
        drawHead(p, in: c, time: 1, hat: hat)
    }

    // MARK: Helpers

    private static func local(_ ctx: GraphicsContext, _ at: CGPoint, _ degrees: Double) -> GraphicsContext {
        var c = ctx
        c.translateBy(x: at.x, y: at.y)
        c.rotate(by: .degrees(degrees))
        return c
    }

    private static func ink(_ c: GraphicsContext, _ path: Path, _ color: Color, width: CGFloat = 2.2) {
        c.fill(path, with: .color(color))
        c.stroke(path, with: .color(line), style: StrokeStyle(lineWidth: width, lineJoin: .round))
    }

    /// Tapered limb with rounded ends, growing down from the origin.
    private static func limb(length l: CGFloat, top w1: CGFloat, bottom w2: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: -w1 / 2, y: 0))
            p.addCurve(to: CGPoint(x: -w2 / 2, y: l), control1: CGPoint(x: -w1 / 2 - 1.5, y: l * 0.4), control2: CGPoint(x: -w2 / 2 - 1, y: l * 0.7))
            p.addQuadCurve(to: CGPoint(x: w2 / 2, y: l), control: CGPoint(x: 0, y: l + w2 * 0.7))
            p.addCurve(to: CGPoint(x: w1 / 2, y: 0), control1: CGPoint(x: w2 / 2 + 1, y: l * 0.7), control2: CGPoint(x: w1 / 2 + 1.5, y: l * 0.4))
            p.addQuadCurve(to: CGPoint(x: -w1 / 2, y: 0), control: CGPoint(x: 0, y: -w1 * 0.6))
        }
    }

    // MARK: Body parts

    private static func drawSpeedLines(in ctx: GraphicsContext, time: Double) {
        for i in 0..<4 {
            let phase = (time * 2.2 + Double(i) * 0.27).truncatingRemainder(dividingBy: 1)
            let y = 110 + CGFloat(i) * 24
            let x0 = 50 - CGFloat(phase) * 40
            let len: CGFloat = 26 + CGFloat(i % 2) * 14
            ctx.stroke(Path { p in
                p.move(to: CGPoint(x: x0, y: y)); p.addLine(to: CGPoint(x: x0 - len, y: y))
            }, with: .color(.white.opacity(0.85 * (1 - phase))), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
    }

    private static func drawTail(_ pose: WolfPose, in ctx: GraphicsContext) {
        let c = local(ctx, pose.tailBase, pose.tailAngle)
        // Big fluffy tail sweeping up-left with a zig-zag fur edge.
        let tail = Path { p in
            p.move(to: CGPoint(x: 6, y: 4))
            p.addCurve(to: CGPoint(x: -34, y: -10), control1: CGPoint(x: -6, y: 10), control2: CGPoint(x: -26, y: 4))
            p.addLine(to: CGPoint(x: -40, y: -20))
            p.addLine(to: CGPoint(x: -46, y: -24))
            p.addLine(to: CGPoint(x: -44, y: -34))
            p.addLine(to: CGPoint(x: -52, y: -42))
            p.addCurve(to: CGPoint(x: -30, y: -52), control1: CGPoint(x: -46, y: -50), control2: CGPoint(x: -38, y: -54))
            p.addCurve(to: CGPoint(x: 4, y: -10), control1: CGPoint(x: -14, y: -46), control2: CGPoint(x: -2, y: -26))
            p.closeSubpath()
        }
        ink(c, tail, furShade)
        let tip = Path { p in
            p.move(to: CGPoint(x: -38, y: -26))
            p.addLine(to: CGPoint(x: -44, y: -34))
            p.addLine(to: CGPoint(x: -52, y: -42))
            p.addCurve(to: CGPoint(x: -30, y: -52), control1: CGPoint(x: -46, y: -50), control2: CGPoint(x: -38, y: -54))
            p.addCurve(to: CGPoint(x: -38, y: -26), control1: CGPoint(x: -26, y: -42), control2: CGPoint(x: -30, y: -30))
        }
        c.fill(tip, with: .color(cream))
    }

    private static func torsoPath() -> Path {
        // Soft pear: narrow shoulders, round tummy.
        Path { p in
            p.move(to: CGPoint(x: 0, y: -36))
            p.addCurve(to: CGPoint(x: 30, y: 8), control1: CGPoint(x: 20, y: -36), control2: CGPoint(x: 29, y: -16))
            p.addCurve(to: CGPoint(x: 0, y: 36), control1: CGPoint(x: 32, y: 28), control2: CGPoint(x: 18, y: 36))
            p.addCurve(to: CGPoint(x: -30, y: 8), control1: CGPoint(x: -18, y: 36), control2: CGPoint(x: -32, y: 28))
            p.addCurve(to: CGPoint(x: 0, y: -36), control1: CGPoint(x: -29, y: -16), control2: CGPoint(x: -20, y: -36))
        }
    }

    private static func drawTorso(_ pose: WolfPose, in ctx: GraphicsContext, shirt: String?) {
        let c = local(ctx, pose.torso, pose.torsoRotation)
        let body = torsoPath()
        ink(c, body, fur)
        var inside = c
        inside.clip(to: body)
        // Cream tummy, shifted right for the ¾ view
        inside.fill(Path(ellipseIn: CGRect(x: -12, y: -10, width: 36, height: 44)), with: .color(cream))
        // Chest fluff
        let fluff = Path { p in
            p.move(to: CGPoint(x: -14, y: -34))
            p.addLine(to: CGPoint(x: -8, y: -20))
            p.addLine(to: CGPoint(x: -2, y: -27))
            p.addLine(to: CGPoint(x: 4, y: -15))
            p.addLine(to: CGPoint(x: 10, y: -25))
            p.addLine(to: CGPoint(x: 18, y: -18))
            p.addLine(to: CGPoint(x: 20, y: -36))
            p.closeSubpath()
        }
        inside.fill(fluff, with: .color(cream))

        if let shirt {
            let rect = CGRect(x: -32, y: -38, width: 64, height: pose.sitting ? 56 : 62)
            var cloth = inside
            cloth.clip(to: Path(rect))
            ShirtArt.paint(shirt, in: cloth, rect: rect, frontX: 6)
            // Hem and collar
            cloth.stroke(Path { p in
                p.move(to: CGPoint(x: rect.minX, y: rect.maxY)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            }, with: .color(line.opacity(0.7)), lineWidth: 2)
            inside.stroke(Path { p in
                p.move(to: CGPoint(x: -10, y: -36)); p.addQuadCurve(to: CGPoint(x: 18, y: -36), control: CGPoint(x: 5, y: -26))
            }, with: .color(line.opacity(0.6)), lineWidth: 2)
            c.stroke(body, with: .color(line), lineWidth: 2.2)
        }
    }

    private static func drawArm(_ arm: Limb, far: Bool, in ctx: GraphicsContext, shirt: String?) {
        let c = local(ctx, arm.anchor, arm.angle)
        let path = limb(length: arm.length, top: 13, bottom: 11)
        ink(c, path, far ? furFar : fur)
        // Paw hand
        let hand = Path(ellipseIn: CGRect(x: -7.5, y: arm.length - 6, width: 15, height: 14))
        ink(c, hand, far ? furFar : fur)
        c.stroke(Path { p in
            p.move(to: CGPoint(x: -2, y: arm.length + 4)); p.addLine(to: CGPoint(x: -2, y: arm.length + 7))
            p.move(to: CGPoint(x: 2.5, y: arm.length + 4)); p.addLine(to: CGPoint(x: 2.5, y: arm.length + 7))
        }, with: .color(line.opacity(0.6)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
        // Sleeve
        if let shirt {
            let sleeve = Path(roundedRect: CGRect(x: -9, y: -6, width: 18, height: 17), cornerRadius: 6)
            var cloth = c
            cloth.clip(to: sleeve)
            ShirtArt.paint(shirt, in: cloth, rect: CGRect(x: -9, y: -6, width: 18, height: 17), frontX: 0)
            if far { cloth.fill(sleeve, with: .color(.black.opacity(0.18))) }
            c.stroke(sleeve, with: .color(line), lineWidth: 2)
        }
    }

    private static func drawLeg(_ leg: Limb, far: Bool, in ctx: GraphicsContext, shoe: String?, time: Double) {
        let c = local(ctx, leg.anchor, leg.angle)
        ink(c, limb(length: leg.length, top: 18, bottom: 14), far ? furFar : fur)
        var foot = c
        foot.translateBy(x: 0, y: leg.length)
        if let shoe {
            foot.translateBy(x: 3, y: 0)
            foot.scaleBy(x: 1.3, y: 1.3)
            if far { foot.opacity = 0.9 }
            ShoeArt.draw(shoe, in: foot, time: time)
            if far { foot.fill(Path(roundedRect: CGRect(x: -11, y: -9, width: 26, height: 17), cornerRadius: 6), with: .color(.black.opacity(0.12))) }
        } else {
            let paw = Path { p in
                p.move(to: CGPoint(x: -9, y: 6))
                p.addCurve(to: CGPoint(x: -6, y: -5), control1: CGPoint(x: -11, y: 1), control2: CGPoint(x: -10, y: -4))
                p.addCurve(to: CGPoint(x: 16, y: 2), control1: CGPoint(x: 4, y: -6), control2: CGPoint(x: 16, y: -4))
                p.addCurve(to: CGPoint(x: 12, y: 8), control1: CGPoint(x: 17, y: 6), control2: CGPoint(x: 15, y: 8))
                p.closeSubpath()
            }
            ink(foot, paw, far ? furFar : fur)
            foot.stroke(Path { p in
                p.move(to: CGPoint(x: 8, y: 3)); p.addLine(to: CGPoint(x: 8, y: 7.5))
                p.move(to: CGPoint(x: 12, y: 3)); p.addLine(to: CGPoint(x: 12, y: 7.5))
            }, with: .color(line.opacity(0.6)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
        }
    }

    // MARK: Head (head-local: centre at origin, ~108×92, facing right)

    private static func headPath() -> Path {
        Path { p in
            p.move(to: CGPoint(x: 0, y: -44))
            p.addCurve(to: CGPoint(x: 46, y: -14), control1: CGPoint(x: 28, y: -46), control2: CGPoint(x: 44, y: -32))
            // right cheek tufts
            p.addLine(to: CGPoint(x: 54, y: -4))
            p.addLine(to: CGPoint(x: 47, y: 2))
            p.addLine(to: CGPoint(x: 55, y: 12))
            p.addLine(to: CGPoint(x: 45, y: 16))
            p.addCurve(to: CGPoint(x: 2, y: 44), control1: CGPoint(x: 40, y: 34), control2: CGPoint(x: 22, y: 44))
            p.addCurve(to: CGPoint(x: -44, y: 22), control1: CGPoint(x: -20, y: 44), control2: CGPoint(x: -38, y: 36))
            // left cheek tufts
            p.addLine(to: CGPoint(x: -56, y: 18))
            p.addLine(to: CGPoint(x: -48, y: 10))
            p.addLine(to: CGPoint(x: -58, y: 2))
            p.addLine(to: CGPoint(x: -48, y: -4))
            p.addCurve(to: CGPoint(x: 0, y: -44), control1: CGPoint(x: -50, y: -28), control2: CGPoint(x: -28, y: -46))
        }
    }

    private static func earPath() -> Path {
        Path { p in
            p.move(to: CGPoint(x: -15, y: 4))
            p.addCurve(to: CGPoint(x: -1, y: -40), control1: CGPoint(x: -17, y: -14), control2: CGPoint(x: -9, y: -34))
            p.addCurve(to: CGPoint(x: 15, y: 4), control1: CGPoint(x: 8, y: -36), control2: CGPoint(x: 16, y: -14))
            p.closeSubpath()
        }
    }

    private static func drawEar(_ c: GraphicsContext, base: CGPoint, angle: Double, far: Bool) {
        let e = local(c, base, angle)
        ink(e, earPath(), far ? furShade : fur)
        var inner = e
        inner.translateBy(x: 0, y: -2)
        inner.scaleBy(x: 0.55, y: 0.65)
        inner.fill(earPath(), with: .color(innerEar))
    }

    static func drawHead(_ pose: WolfPose, in c: GraphicsContext, time: Double, hat: String?) {
        drawEar(c, base: CGPoint(x: -24, y: -34), angle: pose.earBack - 14, far: true)
        drawEar(c, base: CGPoint(x: 18, y: -38), angle: pose.earFront + 10, far: false)

        let head = headPath()
        ink(c, head, fur)
        var face = c
        face.clip(to: head)

        // Light face mask around eyes & muzzle
        let mask = Path { p in
            p.move(to: CGPoint(x: 8, y: -22))
            p.addCurve(to: CGPoint(x: 48, y: 2), control1: CGPoint(x: 28, y: -30), control2: CGPoint(x: 46, y: -14))
            p.addCurve(to: CGPoint(x: 10, y: 46), control1: CGPoint(x: 50, y: 28), control2: CGPoint(x: 32, y: 46))
            p.addCurve(to: CGPoint(x: -36, y: 22), control1: CGPoint(x: -12, y: 46), control2: CGPoint(x: -32, y: 36))
            p.addCurve(to: CGPoint(x: -26, y: -8), control1: CGPoint(x: -40, y: 10), control2: CGPoint(x: -36, y: -2))
            p.addCurve(to: CGPoint(x: -4, y: -4), control1: CGPoint(x: -18, y: -14), control2: CGPoint(x: -10, y: -10))
            p.addCurve(to: CGPoint(x: 8, y: -22), control1: CGPoint(x: 0, y: -10), control2: CGPoint(x: 0, y: -18))
        }
        face.fill(mask, with: .color(cream))
        // Forehead stripe
        face.fill(Path { p in
            p.move(to: CGPoint(x: -6, y: -46)); p.addLine(to: CGPoint(x: 2, y: -24)); p.addLine(to: CGPoint(x: 10, y: -46)); p.closeSubpath()
        }, with: .color(furShade))

        // Muzzle
        let muzzle = Path { p in
            p.move(to: CGPoint(x: 18, y: 4))
            p.addCurve(to: CGPoint(x: 56, y: 2), control1: CGPoint(x: 30, y: -6), control2: CGPoint(x: 50, y: -6))
            p.addCurve(to: CGPoint(x: 54, y: 22), control1: CGPoint(x: 63, y: 8), control2: CGPoint(x: 62, y: 20))
            p.addCurve(to: CGPoint(x: 20, y: 26), control1: CGPoint(x: 44, y: 27), control2: CGPoint(x: 28, y: 30))
            p.addCurve(to: CGPoint(x: 18, y: 4), control1: CGPoint(x: 14, y: 20), control2: CGPoint(x: 14, y: 10))
        }
        ink(c, muzzle, cream, width: 2)

        drawMouth(pose.mouth, in: c, time: time)

        // Nose
        let nose = Path { p in
            p.move(to: CGPoint(x: 47, y: 0))
            p.addCurve(to: CGPoint(x: 63, y: 0), control1: CGPoint(x: 51, y: -5), control2: CGPoint(x: 60, y: -5))
            p.addCurve(to: CGPoint(x: 55, y: 10), control1: CGPoint(x: 65, y: 5), control2: CGPoint(x: 59, y: 10))
            p.addCurve(to: CGPoint(x: 47, y: 0), control1: CGPoint(x: 51, y: 10), control2: CGPoint(x: 45, y: 5))
        }
        c.fill(nose, with: .color(line))
        c.fill(Path(ellipseIn: CGRect(x: 51, y: -2, width: 5, height: 3)), with: .color(.white.opacity(0.7)))

        // Blush
        c.fill(Path(ellipseIn: CGRect(x: 26, y: 10, width: 14, height: 8)), with: .color(blush.opacity(pose.mouth == .frown ? 0.25 : 0.45)))
        c.fill(Path(ellipseIn: CGRect(x: -24, y: 10, width: 12, height: 7)), with: .color(blush.opacity(pose.mouth == .frown ? 0.2 : 0.4)))

        // Eyes: near (right) bigger than far (left) for the ¾ view.
        drawEye(pose, center: CGPoint(x: 26, y: -6), size: CGSize(width: 17, height: 23), near: true, in: c, time: time)
        drawEye(pose, center: CGPoint(x: -6, y: -6), size: CGSize(width: 14, height: 21), near: false, in: c, time: time)
        drawBrows(pose.brows, in: c)

        if pose.bubble { drawBubble(in: c, time: time) }

        if let hat {
            var h = c
            h.translateBy(x: 2, y: -40)
            h.rotate(by: .degrees(-4))
            h.scaleBy(x: 1.55, y: 1.55)
            HatArt.draw(hat, in: h)
        }
    }

    private static func drawEye(_ pose: WolfPose, center: CGPoint, size: CGSize, near: Bool, in c: GraphicsContext, time: Double) {
        let rect = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
        switch pose.eyes {
        case .open, .sad:
            let white = Path(ellipseIn: rect)
            c.fill(white, with: .color(.white))
            var iris = c
            iris.clip(to: white)
            let ir = CGRect(x: center.x - size.width * 0.38 + pose.look.dx, y: center.y - size.height * 0.36 + pose.look.dy, width: size.width * 0.76, height: size.height * 0.76)
            iris.fill(Path(ellipseIn: ir), with: .color(Color(hex: 0x2B2F45)))
            iris.fill(Path(ellipseIn: ir.insetBy(dx: size.width * 0.16, dy: size.height * 0.16)), with: .color(.black))
            // Highlights — bigger & wobblier when sad
            let big: CGFloat = pose.eyes == .sad ? 6.5 : 5
            iris.fill(Path(ellipseIn: CGRect(x: ir.midX - 1, y: ir.minY + 2, width: big, height: big)), with: .color(.white))
            iris.fill(Path(ellipseIn: CGRect(x: ir.minX + 3, y: ir.maxY - 6, width: 2.5, height: 2.5)), with: .color(.white.opacity(0.9)))
            if pose.eyes == .sad {
                // Watery lower lid
                iris.fill(Path(ellipseIn: CGRect(x: rect.minX - 2, y: rect.maxY - 6, width: size.width + 4, height: 8)), with: .color(Color(hex: 0x9BD3FF).opacity(0.55)))
            }
            c.stroke(white, with: .color(line), lineWidth: 2)
            if pose.tear && near {
                let cycle = time.truncatingRemainder(dividingBy: 4)
                if cycle > 2.2 {
                    let k = CGFloat((cycle - 2.2) / 1.8)
                    let drop = Path { p in
                        let x = rect.minX + 3, y = rect.maxY + k * 26
                        p.move(to: CGPoint(x: x, y: y - 6))
                        p.addQuadCurve(to: CGPoint(x: x, y: y + 4), control: CGPoint(x: x + 6, y: y + 2))
                        p.addQuadCurve(to: CGPoint(x: x, y: y - 6), control: CGPoint(x: x - 6, y: y + 2))
                    }
                    c.fill(drop, with: .color(Color(hex: 0x6FC0FF).opacity(Double(1 - k * 0.6))))
                }
            }
        case .happy:
            let arc = Path { p in
                p.move(to: CGPoint(x: rect.minX, y: center.y + 2))
                p.addQuadCurve(to: CGPoint(x: rect.maxX, y: center.y + 2), control: CGPoint(x: center.x, y: center.y - size.height * 0.6))
            }
            c.stroke(arc, with: .color(line), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        case .closed:
            let arc = Path { p in
                p.move(to: CGPoint(x: rect.minX, y: center.y))
                p.addQuadCurve(to: CGPoint(x: rect.maxX, y: center.y), control: CGPoint(x: center.x, y: center.y + size.height * 0.4))
            }
            c.stroke(arc, with: .color(line), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            // Lashes
            c.stroke(Path { p in
                p.move(to: CGPoint(x: rect.minX, y: center.y)); p.addLine(to: CGPoint(x: rect.minX - 3, y: center.y + 3))
            }, with: .color(line), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    private static func drawBrows(_ style: BrowStyle, in c: GraphicsContext) {
        // (outer, inner) for each eye; inner ends point toward the gap between the eyes.
        let near: (CGPoint, CGPoint, CGPoint)
        let far: (CGPoint, CGPoint, CGPoint)
        switch style {
        case .soft:
            near = (CGPoint(x: 34, y: -24), CGPoint(x: 27, y: -30), CGPoint(x: 18, y: -26))
            far = (CGPoint(x: -14, y: -24), CGPoint(x: -7, y: -29), CGPoint(x: 0, y: -26))
        case .sad:
            near = (CGPoint(x: 35, y: -21), CGPoint(x: 26, y: -24), CGPoint(x: 18, y: -32))
            far = (CGPoint(x: -15, y: -21), CGPoint(x: -7, y: -25), CGPoint(x: 0, y: -31))
        case .determined:
            near = (CGPoint(x: 35, y: -30), CGPoint(x: 27, y: -28), CGPoint(x: 18, y: -22))
            far = (CGPoint(x: -15, y: -29), CGPoint(x: -7, y: -27), CGPoint(x: 0, y: -22))
        }
        for b in [near, far] {
            c.stroke(Path { p in p.move(to: b.0); p.addQuadCurve(to: b.2, control: b.1) },
                     with: .color(line), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
        }
    }

    private static func drawMouth(_ style: MouthStyle, in c: GraphicsContext, time: Double) {
        let stroke = StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
        switch style {
        case .smile:
            // Classic cartoon ":3" animal smile under the nose
            c.stroke(Path { p in
                p.move(to: CGPoint(x: 55, y: 10)); p.addLine(to: CGPoint(x: 55, y: 15))
                p.move(to: CGPoint(x: 42, y: 14))
                p.addQuadCurve(to: CGPoint(x: 55, y: 15), control: CGPoint(x: 47, y: 22))
                p.addQuadCurve(to: CGPoint(x: 62, y: 13), control: CGPoint(x: 59, y: 20))
            }, with: .color(line), style: stroke)
        case .grin:
            let mouth = Path { p in
                p.move(to: CGPoint(x: 36, y: 12))
                p.addQuadCurve(to: CGPoint(x: 62, y: 12), control: CGPoint(x: 50, y: 15))
                p.addCurve(to: CGPoint(x: 38, y: 16), control1: CGPoint(x: 60, y: 34), control2: CGPoint(x: 42, y: 34))
                p.closeSubpath()
            }
            c.fill(mouth, with: .color(Color(hex: 0x7A2E3A)))
            var inside = c
            inside.clip(to: mouth)
            inside.fill(Path(ellipseIn: CGRect(x: 42, y: 20, width: 16, height: 14)), with: .color(Color(hex: 0xF07A8A)))
            c.stroke(mouth, with: .color(line), style: stroke)
        case .frown:
            let wobble = CGFloat(sin(time * 9) * 0.6)
            c.stroke(Path { p in
                p.move(to: CGPoint(x: 41, y: 22 + wobble))
                p.addQuadCurve(to: CGPoint(x: 60, y: 20), control: CGPoint(x: 50, y: 13 - wobble))
            }, with: .color(line), style: stroke)
        case .snore:
            let open = CGFloat(2 + sin(time * 1.2) * 1.5)
            c.fill(Path(ellipseIn: CGRect(x: 44, y: 15, width: 9, height: 4 + open)), with: .color(Color(hex: 0x7A2E3A)))
        }
    }

    private static func drawBubble(in c: GraphicsContext, time: Double) {
        let r = CGFloat(4 + (sin(time * 1.2) + 1) * 4.5)
        let center = CGPoint(x: 62 + r * 0.6, y: 10)
        let bubble = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        c.fill(bubble, with: .color(Color(hex: 0xBFE6FF).opacity(0.7)))
        c.stroke(bubble, with: .color(Color(hex: 0x7CC4FF)), lineWidth: 1.2)
        c.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.5, y: center.y - r * 0.6, width: r * 0.45, height: r * 0.35)), with: .color(.white))
    }

    private static func drawZzz(in ctx: GraphicsContext, at origin: CGPoint, time: Double) {
        for i in 0..<3 {
            let phase = (time * 0.4 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let y = origin.y - CGFloat(phase) * 56
            let x = origin.x + CGFloat(sin(phase * .pi * 2)) * 6 + CGFloat(phase) * 18
            let size = 13 + phase * 11
            let text = Text("z").font(.system(size: size, weight: .black, design: .rounded)).foregroundStyle(Color(hex: 0x3C4257).opacity(0.8 * (1 - phase)))
            ctx.draw(text, at: CGPoint(x: x, y: y))
        }
    }
}
