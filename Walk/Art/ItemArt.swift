import SwiftUI

// Placeholder vector art for cosmetics. Each item id from the backend catalog has a case here;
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

// MARK: - Shirts

/// Shirts paint a pattern into a rect; the caller clips (to the body, or to a T-shirt silhouette).
/// Front of the wolf is the +x side of the rect.
enum ShirtArt {
    static func mainColor(_ id: String) -> Color {
        switch id {
        case "shirt_white": Color(hex: 0xF5F5F2)
        case "shirt_striped": .white
        case "shirt_hoodie": Color(hex: 0x2F9E6E)
        case "shirt_jersey": Color(hex: 0xD93A3A)
        case "shirt_tuxedo": Color(hex: 0x23262E)
        case "shirt_gold": Color(hex: 0xF5B82E)
        default: Palette.inkSoft
        }
    }

    /// - Parameter frontX: offset of the garment's centre-front from `rect.midX` (¾ view shifts it right).
    static func paint(_ id: String, in c: GraphicsContext, rect r: CGRect, frontX: CGFloat = 0) {
        let cx = r.midX + frontX
        c.fill(Path(r), with: .color(mainColor(id)))
        switch id {
        case "shirt_white":
            c.fill(Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.08)), with: .color(Color(hex: 0xE3E3DE)))
        case "shirt_striped":
            var y = r.minY + r.height * 0.1
            while y < r.maxY {
                c.fill(Path(CGRect(x: r.minX, y: y, width: r.width, height: max(2.5, r.height * 0.09))), with: .color(Color(hex: 0x24345C)))
                y += max(6, r.height * 0.2)
            }
        case "shirt_hoodie":
            let pocket = Path(roundedRect: CGRect(x: cx - r.width * 0.26, y: r.minY + r.height * 0.58, width: r.width * 0.52, height: r.height * 0.26), cornerRadius: 6)
            c.fill(pocket, with: .color(Color(hex: 0x248257)))
            c.stroke(pocket, with: .color(.black.opacity(0.15)), lineWidth: 1)
            for dx in [-0.1, 0.1] {
                let x = cx + r.width * dx
                c.stroke(Path { $0.move(to: CGPoint(x: x, y: r.minY + r.height * 0.06)); $0.addLine(to: CGPoint(x: x, y: r.minY + r.height * 0.34)) }, with: .color(.white), style: StrokeStyle(lineWidth: max(1.4, r.width * 0.025), lineCap: .round))
            }
        case "shirt_jersey":
            for x in [r.minX + r.width * 0.06, r.maxX - r.width * 0.14] {
                c.fill(Path(CGRect(x: x, y: r.minY, width: r.width * 0.08, height: r.height)), with: .color(.white))
            }
            let size = r.height * 0.42
            c.draw(Text("7").font(.system(size: size, weight: .black, design: .rounded)).foregroundStyle(.white), at: CGPoint(x: cx, y: r.minY + r.height * 0.5))
        case "shirt_tuxedo":
            let front = Path { p in
                p.move(to: CGPoint(x: cx - r.width * 0.2, y: r.minY))
                p.addLine(to: CGPoint(x: cx + r.width * 0.2, y: r.minY))
                p.addLine(to: CGPoint(x: cx, y: r.minY + r.height * 0.62))
                p.closeSubpath()
            }
            c.fill(front, with: .color(.white))
            let by = r.minY + r.height * 0.12, s = r.height * 0.08
            let bow = Path { p in
                p.move(to: CGPoint(x: cx, y: by))
                p.addLine(to: CGPoint(x: cx - s * 1.7, y: by - s))
                p.addLine(to: CGPoint(x: cx - s * 1.7, y: by + s))
                p.closeSubpath()
                p.move(to: CGPoint(x: cx, y: by))
                p.addLine(to: CGPoint(x: cx + s * 1.7, y: by - s))
                p.addLine(to: CGPoint(x: cx + s * 1.7, y: by + s))
                p.closeSubpath()
            }
            c.fill(bow, with: .color(Color(hex: 0xD93A3A)))
            c.fill(circle(cx, by, s * 0.55), with: .color(Color(hex: 0xA82525)))
            for k in 0..<2 { c.fill(circle(cx, by + r.height * (0.18 + CGFloat(k) * 0.14), max(1, s * 0.3)), with: .color(Palette.ink)) }
        case "shirt_gold":
            c.fill(Path(r), with: .linearGradient(Palette.gold, startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.maxY)))
            for i in 0..<4 {
                let x = r.minX + r.width * (0.05 + CGFloat(i) * 0.28)
                let shine = Path { p in
                    p.move(to: CGPoint(x: x, y: r.maxY))
                    p.addLine(to: CGPoint(x: x + r.width * 0.06, y: r.maxY))
                    p.addLine(to: CGPoint(x: x + r.width * 0.3, y: r.minY))
                    p.addLine(to: CGPoint(x: x + r.width * 0.24, y: r.minY))
                    p.closeSubpath()
                }
                c.fill(shine, with: .color(.white.opacity(0.28)))
            }
        default:
            break
        }
    }

    /// T-shirt silhouette for icons.
    static func silhouette(in r: CGRect) -> Path {
        let w = r.width, h = r.height, x = r.minX, y = r.minY
        return Path { p in
            p.move(to: CGPoint(x: x + w * 0.36, y: y + h * 0.04))
            p.addQuadCurve(to: CGPoint(x: x + w * 0.64, y: y + h * 0.04), control: CGPoint(x: x + w * 0.5, y: y + h * 0.2))
            p.addLine(to: CGPoint(x: x + w * 0.98, y: y + h * 0.22))
            p.addLine(to: CGPoint(x: x + w * 0.86, y: y + h * 0.44))
            p.addLine(to: CGPoint(x: x + w * 0.76, y: y + h * 0.38))
            p.addLine(to: CGPoint(x: x + w * 0.76, y: y + h * 0.96))
            p.addLine(to: CGPoint(x: x + w * 0.24, y: y + h * 0.96))
            p.addLine(to: CGPoint(x: x + w * 0.24, y: y + h * 0.38))
            p.addLine(to: CGPoint(x: x + w * 0.14, y: y + h * 0.44))
            p.addLine(to: CGPoint(x: x + w * 0.02, y: y + h * 0.22))
            p.closeSubpath()
        }
    }
}

// MARK: - Shoes

/// Origin = paw centre, forward = +x, ground = +y. Sole bottom at y ≈ 7.
enum ShoeArt {
    static func draw(_ id: String, in c: GraphicsContext, time: Double) {
        let upper = upperPath(high: id == "shoes_hitops")
        let sole = Path(roundedRect: CGRect(x: -11, y: 2.5, width: 26, height: 5), cornerRadius: 2.5)

        if id == "shoes_rocket" {
            let flicker = CGFloat(sin(time * 28) * 2.5 + sin(time * 17) * 1.5)
            let flame = Path { p in
                p.move(to: CGPoint(x: -7, y: 7))
                p.addQuadCurve(to: CGPoint(x: 1, y: 22 + flicker), control: CGPoint(x: -6, y: 15))
                p.addQuadCurve(to: CGPoint(x: 9, y: 7), control: CGPoint(x: 8, y: 15))
                p.closeSubpath()
            }
            c.fill(flame, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFE066), Color(hex: 0xFF6A2B)]), startPoint: CGPoint(x: 0, y: 7), endPoint: CGPoint(x: 0, y: 22)))
        }

        switch id {
        case "shoes_canvas":
            filled(c, upper, Color(hex: 0xE5484D))
            var clip = c
            clip.clip(to: upper)
            clip.fill(Path(ellipseIn: CGRect(x: 6, y: -5, width: 12, height: 10)), with: .color(.white))
            laces(c)
            filled(c, sole, .white)
        case "shoes_slipons":
            filled(c, upper, Color(hex: 0x1F2430))
            var clip = c
            clip.clip(to: upper)
            for i in 0..<6 { for j in 0..<3 where (i + j) % 2 == 0 {
                clip.fill(Path(CGRect(x: -10 + CGFloat(i) * 4, y: -8 + CGFloat(j) * 4, width: 4, height: 4)), with: .color(.white))
            } }
            filled(c, sole, Color(hex: 0xF1F1EE))
        case "shoes_runners":
            filled(c, upper, Color(hex: 0x8BDB3B))
            c.stroke(Path { p in
                p.move(to: CGPoint(x: -7, y: 0)); p.addQuadCurve(to: CGPoint(x: 9, y: -3), control: CGPoint(x: 2, y: 3))
            }, with: .color(Color(hex: 0x1F2430)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            filled(c, Path(roundedRect: CGRect(x: -11, y: 2, width: 26, height: 6.5), cornerRadius: 3), .white)
        case "shoes_hitops":
            filled(c, upper, Color(hex: 0x7C4DFF))
            filled(c, circle(-4, -8, 3.2), .white)
            laces(c)
            filled(c, sole, .white)
        case "shoes_rocket":
            filled(c, upper, Gradient(colors: [Color(hex: 0x9AA4B2), Color(hex: 0x4E5666)]), from: CGPoint(x: 0, y: -8), to: CGPoint(x: 0, y: 4))
            c.fill(Path(CGRect(x: -10, y: -2, width: 24, height: 2.5)), with: .color(Color(hex: 0xFF6A2B)))
            filled(c, sole, Color(hex: 0x3A404C))
        case "shoes_gold":
            filled(c, upper, Palette.gold, from: CGPoint(x: -10, y: -8), to: CGPoint(x: 14, y: 3))
            c.fill(Path { p in
                p.move(to: CGPoint(x: -2, y: -7)); p.addLine(to: CGPoint(x: 1, y: -7)); p.addLine(to: CGPoint(x: -3, y: 2)); p.addLine(to: CGPoint(x: -6, y: 2)); p.closeSubpath()
            }, with: .color(.white.opacity(0.5)))
            filled(c, sole, Color(hex: 0xFFF3CF))
        default:
            filled(c, upper, Palette.inkSoft)
            filled(c, sole, .white)
        }
    }

    private static func upperPath(high: Bool) -> Path {
        Path { p in
            p.move(to: CGPoint(x: -10, y: 3))
            if high {
                p.addLine(to: CGPoint(x: -10, y: -17))
                p.addLine(to: CGPoint(x: -1, y: -17))
                p.addLine(to: CGPoint(x: 1, y: -7))
            } else {
                p.addLine(to: CGPoint(x: -10, y: -5))
                p.addQuadCurve(to: CGPoint(x: -2, y: -8), control: CGPoint(x: -9, y: -9))
            }
            p.addLine(to: CGPoint(x: 4, y: -7))
            p.addQuadCurve(to: CGPoint(x: 14, y: 3), control: CGPoint(x: 15, y: -5))
            p.closeSubpath()
        }
    }

    private static func laces(_ c: GraphicsContext) {
        for x in [0.0, 3.5] {
            c.stroke(Path { p in
                p.move(to: CGPoint(x: x, y: -7)); p.addLine(to: CGPoint(x: x + 2.5, y: -4))
            }, with: .color(.white), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        }
    }
}

// MARK: - Icon rendering

enum ItemArt {
    /// Draws an item alone, fitted into `size` (for shop cards).
    static func drawIcon(_ item: Item, in ctx: GraphicsContext, size: CGSize, time: Double) {
        var c = ctx
        switch item.slot {
        case .head:
            let s = min(size.width / 92, size.height / 62)
            c.translateBy(x: size.width / 2, y: size.height / 2 + 14 * s)
            c.scaleBy(x: s, y: s)
            if item.id == "head_headband" {
                // A band alone reads as a stripe — hint at the head it wraps.
                c.translateBy(x: 0, y: -10)
                c.fill(Path(ellipseIn: CGRect(x: -27, y: -16, width: 54, height: 50)), with: .color(Palette.ink.opacity(0.08)))
            }
            HatArt.draw(item.id, in: c)
        case .shirt:
            let side = min(size.width, size.height) * 0.86
            let rect = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
            let shape = ShirtArt.silhouette(in: rect)
            var clip = c
            clip.clip(to: shape)
            ShirtArt.paint(item.id, in: clip, rect: rect)
            c.stroke(shape, with: .color(outlineColor), lineWidth: 1.5)
        case .shoes:
            let s = min(size.width, size.height) / 32
            c.translateBy(x: size.width / 2 - 2 * s, y: size.height / 2 + (item.id == "shoes_rocket" ? -4 * s : 2 * s))
            c.scaleBy(x: s, y: s)
            ShoeArt.draw(item.id, in: c, time: time)
        }
    }
}
