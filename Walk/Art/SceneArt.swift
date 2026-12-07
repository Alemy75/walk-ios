import SwiftUI

/// Endless parallax landscape behind the wolf. `distance` (pt) drives scrolling.
enum SceneArt {
    /// Fraction of the height where the wolf's feet stand.
    static let groundFraction: CGFloat = 0.70

    struct Sky { let top: Color; let bottom: Color; let night: Bool }

    static func sky(hour: Int) -> Sky {
        switch hour {
        case 6..<10: Sky(top: Color(hex: 0x8EC5FF), bottom: Color(hex: 0xFFD9B3), night: false)
        case 10..<17: Sky(top: Color(hex: 0x6EB6FF), bottom: Color(hex: 0xD3ECFF), night: false)
        case 17..<21: Sky(top: Color(hex: 0x5B6CC9), bottom: Color(hex: 0xFFA27A), night: false)
        default: Sky(top: Color(hex: 0x141A36), bottom: Color(hex: 0x3B4A7A), night: true)
        }
    }

    #if DEBUG
    /// Debug menu «Час»: forces the time of day of the sky. Set by `AppModel`.
    nonisolated(unsafe) static var debugHourOverride: Int?
    #endif

    static func draw(in ctx: GraphicsContext, size: CGSize, distance: Double, time: Double, hour: Int) {
        let w = size.width, h = size.height
        let groundY = h * groundFraction
        #if DEBUG
        let hour = debugHourOverride ?? hour
        #endif
        let sky = sky(hour: hour)

        // Sky
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: [sky.top, sky.bottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: groundY)))

        if sky.night {
            for i in 0..<40 {
                let x = CGFloat(rand(i, 1)) * w, y = CGFloat(rand(i, 2)) * groundY * 0.6
                let tw = 0.5 + 0.5 * sin(time * (1 + rand(i, 3) * 2) + Double(i))
                let r = CGFloat(0.8 + rand(i, 4) * 1.2)
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.4 + 0.6 * tw)))
            }
        }

        // Sun / moon
        let orb = CGPoint(x: w * 0.8, y: h * 0.14)
        if sky.night {
            ctx.fill(circle(orb, 22), with: .color(Color(hex: 0xF1F3FF)))
            ctx.fill(circle(CGPoint(x: orb.x + 9, y: orb.y - 6), 19), with: .color(sky.top))
        } else {
            ctx.fill(circle(orb, 44), with: .color(Color(hex: 0xFFF3B0).opacity(0.35)))
            ctx.fill(circle(orb, 26), with: .color(Color(hex: 0xFFE48A)))
        }

        // Clouds drift a little even when standing still.
        for i in 0..<4 {
            let span = Double(w) + 220
            let raw = Double(i) * span / 4 - (time * 7 + distance * 0.06) - rand(i, 9) * 60
            let x = CGFloat(positiveMod(raw, span) - 110)
            let y = h * CGFloat(0.08 + rand(i, 7) * 0.22)
            cloud(ctx, at: CGPoint(x: x, y: y), scale: CGFloat(0.7 + rand(i, 8) * 0.6), night: sky.night)
        }

        // Far mountains
        tiles(width: w, spacing: 150, offset: distance * 0.12) { i, x in
            let peak = groundY - CGFloat(70 + rand(i, 11) * 90)
            let half = CGFloat(110 + rand(i, 12) * 60)
            let m = Path { p in
                p.move(to: CGPoint(x: x - half, y: groundY - 20))
                p.addLine(to: CGPoint(x: x, y: peak))
                p.addLine(to: CGPoint(x: x + half, y: groundY - 20))
                p.closeSubpath()
            }
            ctx.fill(m, with: .color(sky.night ? Color(hex: 0x2D3A5E) : Color(hex: 0xA9B7D6)))
            let capH = (groundY - 20 - peak) * 0.22
            let cap = Path { p in
                p.move(to: CGPoint(x: x, y: peak))
                p.addLine(to: CGPoint(x: x - half * capH / (groundY - 20 - peak), y: peak + capH))
                p.addLine(to: CGPoint(x: x, y: peak + capH * 0.7))
                p.addLine(to: CGPoint(x: x + half * capH / (groundY - 20 - peak), y: peak + capH))
                p.closeSubpath()
            }
            ctx.fill(cap, with: .color(.white.opacity(sky.night ? 0.35 : 0.85)))
        }

        // Mid hills with pines
        let hillOffset = distance * 0.4
        let hill = Path { p in
            p.move(to: CGPoint(x: 0, y: groundY))
            var x: CGFloat = 0
            while x <= w + 8 {
                let u = Double(x) + hillOffset
                p.addLine(to: CGPoint(x: x, y: groundY - CGFloat(34 + 14 * sin(u / 90) + 8 * sin(u / 37))))
                x += 8
            }
            p.addLine(to: CGPoint(x: w, y: groundY))
            p.closeSubpath()
        }
        ctx.fill(hill, with: .color(sky.night ? Color(hex: 0x2F4F45) : Color(hex: 0x7DBA74)))
        tiles(width: w, spacing: 64, offset: hillOffset) { i, x in
            guard rand(i, 21) > 0.35 else { return }
            let u = Double(x) + hillOffset
            let base = groundY - CGFloat(30 + 14 * sin(u / 90) + 8 * sin(u / 37))
            pine(ctx, at: CGPoint(x: x, y: base + 6), height: CGFloat(34 + rand(i, 22) * 30), night: sky.night)
        }

        // Ground
        ctx.fill(Path(CGRect(x: 0, y: groundY - 10, width: w, height: h - groundY + 10)), with: .color(sky.night ? Color(hex: 0x3F6B4A) : Color(hex: 0x8CC56E)))
        // Path the wolf walks on
        ctx.fill(Path(CGRect(x: 0, y: groundY - 6, width: w, height: 34)), with: .color(sky.night ? Color(hex: 0x8C7D62) : Color(hex: 0xE8D4A6)))
        ctx.fill(Path(CGRect(x: 0, y: groundY + 26, width: w, height: 3)), with: .color(.black.opacity(0.06)))
        tiles(width: w, spacing: 46, offset: distance) { i, x in
            let y = groundY + CGFloat(2 + rand(i, 31) * 22)
            let r = CGFloat(1.5 + rand(i, 32) * 2.5)
            ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2.2, height: r * 1.4)), with: .color(Color(hex: 0xBFA97A).opacity(0.8)))
        }
        // Foreground grass tufts move faster than the path.
        tiles(width: w, spacing: 38, offset: distance * 1.25) { i, x in
            let y = groundY + 46 + CGFloat(rand(i, 41)) * (h - groundY - 60)
            tuft(ctx, at: CGPoint(x: x, y: y), size: CGFloat(6 + rand(i, 42) * 6), night: sky.night)
        }
    }

    // MARK: Helpers

    static func rand(_ i: Int, _ salt: Int) -> Double {
        let v = sin(Double(i) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return v - floor(v)
    }

    private static func positiveMod(_ a: Double, _ m: Double) -> Double {
        let r = a.truncatingRemainder(dividingBy: m)
        return r < 0 ? r + m : r
    }

    /// Calls `body(index, x)` for every tile visible across `width` at the given scroll offset.
    private static func tiles(width: CGFloat, spacing: Double, offset: Double, _ body: (Int, CGFloat) -> Void) {
        let first = Int(floor(offset / spacing)) - 2
        let last = Int(ceil((offset + Double(width)) / spacing)) + 2
        for i in first...last { body(i, CGFloat(Double(i) * spacing - offset)) }
    }

    private static func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    private static func cloud(_ ctx: GraphicsContext, at p: CGPoint, scale s: CGFloat, night: Bool) {
        let color = Color.white.opacity(night ? 0.18 : 0.9)
        for (dx, dy, r) in [(CGFloat(-26), CGFloat(4), CGFloat(16)), (0, -6, 22), (26, 4, 15), (8, 8, 16)] {
            ctx.fill(circle(CGPoint(x: p.x + dx * s, y: p.y + dy * s), r * s), with: .color(color))
        }
    }

    private static func pine(_ ctx: GraphicsContext, at p: CGPoint, height h: CGFloat, night: Bool) {
        ctx.fill(Path(CGRect(x: p.x - 2.5, y: p.y - 8, width: 5, height: 10)), with: .color(Color(hex: 0x6B4A2E)))
        let color = night ? Color(hex: 0x23443A) : Color(hex: 0x4F8F5A)
        for k in 0..<3 {
            let top = p.y - h + CGFloat(k) * h * 0.22
            let half = h * (0.22 + CGFloat(k) * 0.08)
            ctx.fill(Path { path in
                path.move(to: CGPoint(x: p.x, y: top))
                path.addLine(to: CGPoint(x: p.x - half, y: top + h * 0.42))
                path.addLine(to: CGPoint(x: p.x + half, y: top + h * 0.42))
                path.closeSubpath()
            }, with: .color(color))
        }
    }

    private static func tuft(_ ctx: GraphicsContext, at p: CGPoint, size s: CGFloat, night: Bool) {
        let color = night ? Color(hex: 0x2E5238) : Color(hex: 0x5FA34F)
        ctx.fill(Path { path in
            path.move(to: CGPoint(x: p.x - s, y: p.y))
            path.addLine(to: CGPoint(x: p.x - s * 0.5, y: p.y - s * 1.4))
            path.addLine(to: CGPoint(x: p.x, y: p.y - s * 0.3))
            path.addLine(to: CGPoint(x: p.x + s * 0.3, y: p.y - s * 1.7))
            path.addLine(to: CGPoint(x: p.x + s * 0.6, y: p.y - s * 0.2))
            path.addLine(to: CGPoint(x: p.x + s, y: p.y - s * 1.1))
            path.addLine(to: CGPoint(x: p.x + s * 1.1, y: p.y))
            path.closeSubpath()
        }, with: .color(color))
    }
}
