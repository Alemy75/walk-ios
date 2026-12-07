import SwiftUI

// Placeholder vector art for cosmetics (hats only). Each item id from the backend catalog has a case here;
// unknown ids fall back to a neutral shape, so new server items never crash the client.

private let outlineColor = Color(hex: 0x2A2E39).opacity(0.55)

private func filled(_ c: GraphicsContext, _ p: Path, _ color: Color) {
    c.fill(p, with: .color(color))
    c.stroke(p, with: .color(outlineColor), lineWidth: 1.2)
}

private func filled(_ c: GraphicsContext, _ p: Path, _ gradient: Gradient, from: CGPoint, to: CGPoint) {
    c.fill(p, with: .linearGradient(gradient, startPoint: from, endPoint: to))
    c.stroke(p, with: .color(outlineColor), lineWidth: 1.2)
}

private func dome(rx: CGFloat, top: CGFloat, baseY: CGFloat) -> Path {
    Path { p in
        p.move(to: CGPoint(x: -rx, y: baseY))
        p.addQuadCurve(to: CGPoint(x: rx, y: baseY), control: CGPoint(x: 0, y: top))
        p.closeSubpath()
    }
}

private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

// MARK: - Hats

/// Origin = top of the head, up is −y, wolf faces +x. Head radius ≈ 28.
enum HatArt {
    static func draw(_ id: String, in c: GraphicsContext) {
        switch id {
        case "head_cap":
            filled(c, dome(rx: 22, top: -34, baseY: 4), Color(hex: 0xE5484D))
            filled(c, Path(roundedRect: CGRect(x: 8, y: -1, width: 30, height: 7), cornerRadius: 3.5), Color(hex: 0xB9333A))
            c.stroke(Path { $0.move(to: CGPoint(x: 0, y: -14)); $0.addLine(to: CGPoint(x: 2, y: 3)) }, with: .color(.black.opacity(0.18)), lineWidth: 1)
            c.fill(circle(0, -14, 3), with: .color(Color(hex: 0xB9333A)))

        case "head_beanie":
            filled(c, dome(rx: 24, top: -40, baseY: 4), Color(hex: 0x3E63DD))
            let band = Path(roundedRect: CGRect(x: -26, y: -5, width: 52, height: 12), cornerRadius: 6)
            filled(c, band, Color(hex: 0x2D4CC0))
            for x in stride(from: -20, through: 20, by: 6) {
                c.stroke(Path { $0.move(to: CGPoint(x: CGFloat(x), y: -3)); $0.addLine(to: CGPoint(x: CGFloat(x), y: 5)) }, with: .color(.white.opacity(0.25)), lineWidth: 1.2)
            }
            filled(c, circle(0, -21, 8), .white)

        case "head_headband":
            let band = Path(roundedRect: CGRect(x: -26, y: 8, width: 52, height: 10), cornerRadius: 5)
            filled(c, band, .white)
            c.fill(Path(CGRect(x: -26, y: 11.5, width: 52, height: 3)), with: .color(Color(hex: 0xE5484D)))
            for (dy, rot) in [(CGFloat(10), 25.0), (CGFloat(14), 50.0)] {
                var t = c
                t.translateBy(x: -24, y: dy)
                t.rotate(by: .degrees(rot))
                filled(t, Path(roundedRect: CGRect(x: -16, y: -3, width: 16, height: 6), cornerRadius: 3), .white)
            }

        case "head_cowboy":
            filled(c, Path(ellipseIn: CGRect(x: -42, y: -4, width: 84, height: 14)), Color(hex: 0x8B5A2B))
            let crown = Path { p in
                p.move(to: CGPoint(x: -17, y: 3))
                p.addLine(to: CGPoint(x: -15, y: -20))
                p.addQuadCurve(to: CGPoint(x: 0, y: -22), control: CGPoint(x: -8, y: -30))
                p.addQuadCurve(to: CGPoint(x: 15, y: -20), control: CGPoint(x: 8, y: -30))
                p.addLine(to: CGPoint(x: 17, y: 3))
                p.closeSubpath()
            }
            filled(c, crown, Color(hex: 0xA06A34))
            c.fill(Path(CGRect(x: -17, y: -5, width: 34, height: 5)), with: .color(Color(hex: 0x4A2E15)))

        case "head_viking":
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                let horn = Path { p in
                    p.move(to: CGPoint(x: 18 * s, y: -4))
                    p.addQuadCurve(to: CGPoint(x: 40 * s, y: -36), control: CGPoint(x: 44 * s, y: -8))
                    p.addQuadCurve(to: CGPoint(x: 16 * s, y: -16), control: CGPoint(x: 32 * s, y: -18))
                    p.closeSubpath()
                }
                filled(c, horn, Color(hex: 0xF1E6C8))
            }
            filled(c, dome(rx: 26, top: -42, baseY: 6), Gradient(colors: [Color(hex: 0xDDE3EA), Color(hex: 0x9AA4B2)]), from: CGPoint(x: -20, y: -30), to: CGPoint(x: 20, y: 6))
            filled(c, Path(roundedRect: CGRect(x: -27, y: -1, width: 54, height: 8), cornerRadius: 3), Color(hex: 0x7D8796))
            for x in stride(from: -20, through: 20, by: 10) { c.fill(circle(CGFloat(x), 3, 1.6), with: .color(Color(hex: 0xE9EDF2))) }

        case "head_crown":
            let crown = Path { p in
                p.move(to: CGPoint(x: -20, y: 4))
                p.addLine(to: CGPoint(x: -23, y: -20))
                p.addLine(to: CGPoint(x: -11, y: -8))
                p.addLine(to: CGPoint(x: 0, y: -27))
                p.addLine(to: CGPoint(x: 11, y: -8))
                p.addLine(to: CGPoint(x: 23, y: -20))
                p.addLine(to: CGPoint(x: 20, y: 4))
                p.closeSubpath()
            }
            filled(c, crown, Palette.gold, from: CGPoint(x: 0, y: -27), to: CGPoint(x: 0, y: 4))
            for (x, y) in [(-23.0, -20.0), (0.0, -27.0), (23.0, -20.0)] { filled(c, circle(CGFloat(x), CGFloat(y), 3), Color(hex: 0xFFE7A3)) }
            filled(c, circle(0, -3, 3.6), Color(hex: 0xE5484D))
            filled(c, circle(-11, -2, 2.6), Color(hex: 0x3E7BFA))
            filled(c, circle(11, -2, 2.6), Color(hex: 0x2FA36B))

        case "head_moon_bandana":
            let navy = Color(hex: 0x1E2A5A)
            filled(c, Path { p in
                p.move(to: CGPoint(x: -23, y: 2)); p.addLine(to: CGPoint(x: -42, y: -8)); p.addLine(to: CGPoint(x: -36, y: 10)); p.closeSubpath()
            }, navy)
            filled(c, Path { p in
                p.move(to: CGPoint(x: -23, y: 6)); p.addLine(to: CGPoint(x: -38, y: 20)); p.addLine(to: CGPoint(x: -27, y: 18)); p.closeSubpath()
            }, navy)
            filled(c, dome(rx: 25, top: -36, baseY: 8), navy)
            c.fill(circle(3, -8, 7), with: .color(Color(hex: 0xFFD45C)))
            c.fill(circle(6.5, -10.5, 6), with: .color(navy))
            for (x, y) in [(-12.0, -4.0), (15.0, 0.0), (-4.0, -18.0)] { star(c, CGPoint(x: x, y: y), 2.4) }

        default:
            filled(c, dome(rx: 22, top: -30, baseY: 4), Palette.inkSoft)
        }
    }

    private static func star(_ c: GraphicsContext, _ at: CGPoint, _ r: CGFloat) {
        let p = Path { p in
            p.move(to: CGPoint(x: at.x, y: at.y - r * 1.6))
            p.addLine(to: CGPoint(x: at.x + r * 0.45, y: at.y - r * 0.45))
            p.addLine(to: CGPoint(x: at.x + r * 1.6, y: at.y))
            p.addLine(to: CGPoint(x: at.x + r * 0.45, y: at.y + r * 0.45))
            p.addLine(to: CGPoint(x: at.x, y: at.y + r * 1.6))
            p.addLine(to: CGPoint(x: at.x - r * 0.45, y: at.y + r * 0.45))
            p.addLine(to: CGPoint(x: at.x - r * 1.6, y: at.y))
            p.addLine(to: CGPoint(x: at.x - r * 0.45, y: at.y - r * 0.45))
            p.closeSubpath()
        }
        c.fill(p, with: .color(.white))
    }
}

// MARK: - Icon rendering

enum ItemArt {
    /// Draws an item alone, fitted into `size` (for shop cards).
    static func drawIcon(_ item: Item, in ctx: GraphicsContext, size: CGSize) {
        var c = ctx
        let s = min(size.width / 92, size.height / 62)
        c.translateBy(x: size.width / 2, y: size.height / 2 + 14 * s)
        c.scaleBy(x: s, y: s)
        if item.id == "head_headband" {
            // A band alone reads as a stripe — hint at the head it wraps.
            c.translateBy(x: 0, y: -10)
            c.fill(Path(ellipseIn: CGRect(x: -27, y: -16, width: 54, height: 50)), with: .color(Palette.ink.opacity(0.08)))
        }
        HatArt.draw(item.id, in: c)
    }
}
