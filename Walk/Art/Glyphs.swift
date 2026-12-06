import SwiftUI

/// Monochrome UI icons drawn as paths in a unit square (no SF Symbols, no bitmaps).
struct Glyph: Shape {
    enum Kind { case wolf, hanger, trophy, person, plus, check, lock, close, copy, share, chevronRight }
    let kind: Kind

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let ox = rect.midX - s / 2, oy = rect.midY - s / 2
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        func stroked(_ p: Path, _ width: CGFloat = 0.09) -> Path {
            p.strokedPath(StrokeStyle(lineWidth: s * width, lineCap: .round, lineJoin: .round))
        }

        switch kind {
        case .wolf:
            var p = Path()
            p.move(to: pt(0.16, 0.06))
            p.addLine(to: pt(0.38, 0.30))
            p.addQuadCurve(to: pt(0.62, 0.30), control: pt(0.5, 0.25))
            p.addLine(to: pt(0.84, 0.06))
            p.addLine(to: pt(0.88, 0.50))
            p.addQuadCurve(to: pt(0.5, 0.95), control: pt(0.80, 0.80))
            p.addQuadCurve(to: pt(0.12, 0.50), control: pt(0.20, 0.80))
            p.closeSubpath()
            // Eyes and nose cut out (even-odd fill).
            p.addEllipse(in: CGRect(origin: pt(0.32, 0.46), size: CGSize(width: s * 0.1, height: s * 0.1)))
            p.addEllipse(in: CGRect(origin: pt(0.58, 0.46), size: CGSize(width: s * 0.1, height: s * 0.1)))
            p.addEllipse(in: CGRect(origin: pt(0.43, 0.68), size: CGSize(width: s * 0.14, height: s * 0.09)))
            return p
        case .hanger:
            var p = Path()
            p.move(to: pt(0.40, 0.24))
            p.addQuadCurve(to: pt(0.6, 0.22), control: pt(0.48, 0.04))
            p.addQuadCurve(to: pt(0.5, 0.40), control: pt(0.66, 0.34))
            p.move(to: pt(0.5, 0.40))
            p.addLine(to: pt(0.08, 0.76))
            p.addLine(to: pt(0.92, 0.76))
            p.closeSubpath()
            return stroked(p, 0.085)
        case .trophy:
            var p = Path()
            p.move(to: pt(0.27, 0.12))
            p.addLine(to: pt(0.73, 0.12))
            p.addLine(to: pt(0.71, 0.36))
            p.addQuadCurve(to: pt(0.29, 0.36), control: pt(0.5, 0.70))
            p.closeSubpath()
            p.addRect(CGRect(origin: pt(0.44, 0.52), size: CGSize(width: s * 0.12, height: s * 0.2)))
            p.addRoundedRect(in: CGRect(origin: pt(0.28, 0.72), size: CGSize(width: s * 0.44, height: s * 0.12)), cornerSize: CGSize(width: s * 0.04, height: s * 0.04))
            var handles = Path()
            handles.move(to: pt(0.28, 0.18))
            handles.addQuadCurve(to: pt(0.32, 0.42), control: pt(0.04, 0.2))
            handles.move(to: pt(0.72, 0.18))
            handles.addQuadCurve(to: pt(0.68, 0.42), control: pt(0.96, 0.2))
            p.addPath(stroked(handles, 0.07))
            return p
        case .person:
            var p = Path()
            p.addEllipse(in: CGRect(origin: pt(0.32, 0.08), size: CGSize(width: s * 0.36, height: s * 0.36)))
            p.move(to: pt(0.14, 0.92))
            p.addCurve(to: pt(0.86, 0.92), control1: pt(0.14, 0.48), control2: pt(0.86, 0.48))
            p.closeSubpath()
            return p
        case .plus:
            var p = Path()
            p.move(to: pt(0.5, 0.18)); p.addLine(to: pt(0.5, 0.82))
            p.move(to: pt(0.18, 0.5)); p.addLine(to: pt(0.82, 0.5))
            return stroked(p, 0.12)
        case .check:
            var p = Path()
            p.move(to: pt(0.18, 0.52)); p.addLine(to: pt(0.42, 0.74)); p.addLine(to: pt(0.84, 0.28))
            return stroked(p, 0.13)
        case .lock:
            var p = Path()
            p.addRoundedRect(in: CGRect(origin: pt(0.2, 0.44), size: CGSize(width: s * 0.6, height: s * 0.46)), cornerSize: CGSize(width: s * 0.08, height: s * 0.08))
            var shackle = Path()
            shackle.move(to: pt(0.32, 0.46))
            shackle.addLine(to: pt(0.32, 0.32))
            shackle.addQuadCurve(to: pt(0.68, 0.32), control: pt(0.5, 0.04))
            shackle.addLine(to: pt(0.68, 0.46))
            p.addPath(stroked(shackle, 0.1))
            return p
        case .close:
            var p = Path()
            p.move(to: pt(0.24, 0.24)); p.addLine(to: pt(0.76, 0.76))
            p.move(to: pt(0.76, 0.24)); p.addLine(to: pt(0.24, 0.76))
            return stroked(p, 0.12)
        case .copy:
            var p = Path()
            p.addRoundedRect(in: CGRect(origin: pt(0.34, 0.12), size: CGSize(width: s * 0.5, height: s * 0.56)), cornerSize: CGSize(width: s * 0.08, height: s * 0.08))
            p.move(to: pt(0.2, 0.32)); p.addLine(to: pt(0.2, 0.88)); p.addLine(to: pt(0.62, 0.88))
            return stroked(p, 0.08)
        case .share:
            var p = Path()
            p.move(to: pt(0.5, 0.1)); p.addLine(to: pt(0.5, 0.6))
            p.move(to: pt(0.32, 0.26)); p.addLine(to: pt(0.5, 0.1)); p.addLine(to: pt(0.68, 0.26))
            p.move(to: pt(0.3, 0.42)); p.addLine(to: pt(0.2, 0.42)); p.addLine(to: pt(0.2, 0.9)); p.addLine(to: pt(0.8, 0.9)); p.addLine(to: pt(0.8, 0.42)); p.addLine(to: pt(0.7, 0.42))
            return stroked(p, 0.08)
        case .chevronRight:
            var p = Path()
            p.move(to: pt(0.38, 0.2)); p.addLine(to: pt(0.66, 0.5)); p.addLine(to: pt(0.38, 0.8))
            return stroked(p, 0.11)
        }
    }
}

struct GlyphView: View {
    let kind: Glyph.Kind
    var size: CGFloat = 22
    var body: some View {
        Glyph(kind: kind)
            .fill(style: FillStyle(eoFill: kind == .wolf))
            .frame(width: size, height: size)
    }
}

/// Gold coin with a paw print.
struct CoinView: View {
    var size: CGFloat = 20
    var body: some View {
        Canvas { ctx, sz in
            let r = min(sz.width, sz.height) / 2
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            ctx.fill(disc, with: .linearGradient(Palette.gold, startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: sz.width, y: sz.height)))
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r * 0.78, y: c.y - r * 0.78, width: r * 1.56, height: r * 1.56)), with: .color(Palette.coinDark.opacity(0.6)), lineWidth: max(1, r * 0.1))
            let ink = Palette.coinDark
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.28, y: c.y - r * 0.02, width: r * 0.56, height: r * 0.42)), with: .color(ink))
            for (dx, dy) in [(-0.34, -0.2), (-0.12, -0.38), (0.12, -0.38), (0.34, -0.2)] {
                ctx.fill(Path(ellipseIn: CGRect(x: c.x + r * dx - r * 0.1, y: c.y + r * dy - r * 0.12, width: r * 0.2, height: r * 0.24)), with: .color(ink))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct FlameView: View {
    var size: CGFloat = 20
    var lit = true
    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width, h = sz.height
            let outer = Path { p in
                p.move(to: CGPoint(x: w * 0.5, y: h * 0.02))
                p.addCurve(to: CGPoint(x: w * 0.5, y: h * 0.98), control1: CGPoint(x: w * 1.05, y: h * 0.42), control2: CGPoint(x: w * 0.98, y: h * 0.98))
                p.addCurve(to: CGPoint(x: w * 0.5, y: h * 0.02), control1: CGPoint(x: w * 0.02, y: h * 0.98), control2: CGPoint(x: w * 0.02, y: h * 0.5))
            }
            let colors = lit ? [Color(hex: 0xFFB13B), Palette.flame] : [Color(hex: 0xC8CDD6), Color(hex: 0x9AA3B2)]
            ctx.fill(outer, with: .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: h)))
            let inner = Path { p in
                p.move(to: CGPoint(x: w * 0.5, y: h * 0.42))
                p.addCurve(to: CGPoint(x: w * 0.5, y: h * 0.92), control1: CGPoint(x: w * 0.78, y: h * 0.62), control2: CGPoint(x: w * 0.74, y: h * 0.92))
                p.addCurve(to: CGPoint(x: w * 0.5, y: h * 0.42), control1: CGPoint(x: w * 0.26, y: h * 0.92), control2: CGPoint(x: w * 0.26, y: h * 0.66))
            }
            ctx.fill(inner, with: .color(lit ? Color(hex: 0xFFE38A) : .white.opacity(0.5)))
        }
        .frame(width: size * 0.8, height: size)
        .accessibilityHidden(true)
    }
}

/// Gift box shown on the scene while the daily reward is waiting.
struct GiftBoxView: View {
    var size: CGFloat = 54
    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width, h = sz.height
            let box = Path(roundedRect: CGRect(x: w * 0.12, y: h * 0.42, width: w * 0.76, height: h * 0.54), cornerRadius: 4)
            let lid = Path(roundedRect: CGRect(x: w * 0.06, y: h * 0.3, width: w * 0.88, height: h * 0.16), cornerRadius: 4)
            ctx.fill(box, with: .color(Color(hex: 0xE5484D)))
            ctx.fill(lid, with: .color(Color(hex: 0xF0646A)))
            let ribbon = Palette.coin
            ctx.fill(Path(CGRect(x: w * 0.44, y: h * 0.3, width: w * 0.12, height: h * 0.66)), with: .color(ribbon))
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                let loop = Path { p in
                    p.move(to: CGPoint(x: w * 0.5, y: h * 0.3))
                    p.addCurve(to: CGPoint(x: w * 0.5, y: h * 0.3), control1: CGPoint(x: w * (0.5 + 0.38 * s), y: h * 0.0), control2: CGPoint(x: w * (0.5 + 0.42 * s), y: h * 0.32))
                }
                ctx.fill(loop, with: .color(ribbon))
            }
            ctx.stroke(box, with: .color(.black.opacity(0.15)), lineWidth: 1)
            ctx.stroke(lid, with: .color(.black.opacity(0.15)), lineWidth: 1)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
