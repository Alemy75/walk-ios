import SwiftUI

extension Font {
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Compact glassy capsule used for HUD elements over the scene.
struct HUDPill<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        HStack(spacing: 6) { content }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
    }
}

struct CoinBadge: View {
    let balance: Int
    var body: some View {
        HUDPill {
            CoinView(size: 20)
            Text(Format.number(balance))
                .font(.rounded(16, .bold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText(value: Double(balance)))
        }
        .animation(.snappy, value: balance)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Format.coins(balance))
    }
}

struct StreakBadge: View {
    let streak: Int
    var body: some View {
        HUDPill {
            FlameView(size: 20, lit: streak > 0)
            Text("\(streak)")
                .font(.rounded(16, .bold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Серия: \(Format.days(streak))")
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = Palette.accent
    var enabled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rounded(17, .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(enabled ? color : Color(hex: 0xC3C8D1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rounded(16, .semibold))
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(Color(hex: 0xEDEFF3), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

/// Round icon button for toolbars.
struct IconButton: View {
    let glyph: Glyph.Kind
    var tint: Color = Palette.ink
    var background: Color = Color(hex: 0xEDEFF3)
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            GlyphView(kind: glyph, size: 16)
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(background, in: Circle())
        }
        .buttonStyle(.plain)
    }
}

struct ScreenHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .center) {
            Text(title).font(.rounded(30, .heavy)).foregroundStyle(Palette.ink)
            Spacer()
            trailing
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }
}

/// Segmented control with a sliding capsule.
struct CapsulePicker<T: Hashable & Identifiable>: View {
    let options: [T]
    @Binding var selection: T
    let title: (T) -> String
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let selected = option == selection
                Button {
                    withAnimation(.snappy) { selection = option }
                } label: {
                    Text(title(option))
                        .font(.rounded(14, selected ? .bold : .medium))
                        .foregroundStyle(selected ? Palette.ink : Palette.inkSoft)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background {
                            if selected {
                                Capsule().fill(.white).shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "pill", in: ns)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color(hex: 0xE7EAF0), in: Capsule())
    }
}

/// Transient message at the top of the screen.
struct NoticeBanner: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.rounded(15, .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Palette.ink.opacity(0.88), in: Capsule())
            .padding(.horizontal, 24)
            .multilineTextAlignment(.center)
    }
}

/// Small red error line shown right under the action that failed (used inside sheets,
/// where the root `NoticeBanner` would be hidden behind the presentation).
struct InlineError: View {
    let text: String?
    var body: some View {
        if let text {
            Text(text)
                .font(.rounded(13, .semibold))
                .foregroundStyle(Palette.danger)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .transition(.opacity)
                .accessibilityLabel("Ошибка: \(text)")
        }
    }
}

/// Compact «+N» coin pill for screens other than Home (Home has its own rising toast over the wolf).
struct EarnedPill: View {
    let coins: Int
    var body: some View {
        HStack(spacing: 5) {
            CoinView(size: 20)
            Text("+\(Format.number(coins))").font(.rounded(18, .heavy)).foregroundStyle(Palette.coinDark)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.white, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Получено \(Format.coins(coins))")
    }
}

/// Sheet sized to its content (scrolls if the screen is too short), optionally expandable to `.large`.
private struct FittedSheet: ViewModifier {
    var expandable: Bool
    @State private var contentHeight: CGFloat = 360
    @State private var bottomInset: CGFloat = 0

    func body(content: Content) -> some View {
        let fitted = PresentationDetent.height(ceil(contentHeight + bottomInset))
        ScrollView {
            content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .presentationDetents(expandable ? [fitted, .large] : [fitted])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.paper)
    }
}

extension View {
    /// Sizes a sheet to its content instead of a fixed `.medium`, so it fits on iPhone SE and big phones alike.
    func fittedSheet(expandable: Bool = false) -> some View {
        modifier(FittedSheet(expandable: expandable))
    }
}

extension View {
    /// Light, warm page background for non-scene screens.
    func pageBackground() -> some View {
        background(Palette.paper.ignoresSafeArea())
    }
}
