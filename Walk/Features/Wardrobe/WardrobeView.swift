import SwiftUI

/// Try-on preview on top, catalog grid below, one contextual action button.
struct WardrobeView: View {
    @Environment(AppModel.self) private var model
    @State private var slot: Slot = .head
    @State private var selected: Item?
    @State private var busy = false

    private var me: Me? { model.me }

    private var items: [Item] {
        model.config.items
            .filter { $0.slot == slot }
            .sorted { ($0.exclusive ? 1 : 0, $0.price) < ($1.exclusive ? 1 : 0, $1.price) }
    }

    /// What the wolf wears in the preview: equipped outfit + the selected item tried on.
    private var preview: Equipped {
        var e = me?.equipped ?? .none
        if let selected { e[selected.slot] = selected.id }
        return e
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Гардероб") { CoinBadge(balance: me?.balance ?? 0) }

            PreviewStage(outfit: preview)
                .frame(height: 230)
                .padding(.horizontal, 16)
                .padding(.top, 8)

            SlotPicker(slot: $slot)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .onChange(of: slot) { _, _ in withAnimation(.snappy) { selected = nil } }

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(items) { item in
                        ItemCard(
                            item: item,
                            state: state(of: item),
                            selected: selected?.id == item.id
                        )
                        .onTapGesture {
                            withAnimation(.snappy) { selected = selected?.id == item.id ? nil : item }
                            UISelectionFeedbackGenerator().selectionChanged()
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, selected == nil ? 12 : 110)
            }
            .tabBarInset()
        }
        .pageBackground()
        .overlay(alignment: .bottom) {
            if let selected {
                ActionBar(item: selected, state: state(of: selected), busy: busy, perform: { await perform(selected) })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: selected)
    }

    enum ItemState: Equatable {
        case equipped, owned, affordable, tooExpensive(missing: Int), locked
    }

    private func state(of item: Item) -> ItemState {
        guard let me else { return .locked }
        if me.equipped[item.slot] == item.id { return .equipped }
        if me.owns(item.id) { return .owned }
        if item.exclusive { return .locked }
        return me.balance >= item.price ? .affordable : .tooExpensive(missing: item.price - me.balance)
    }

    private func perform(_ item: Item) async {
        busy = true
        defer { busy = false }
        switch state(of: item) {
        case .equipped:
            await model.equip(item.slot, nil)
        case .owned:
            await model.equip(item.slot, item.id)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .affordable:
            if await model.buy(item) {
                await model.equip(item.slot, item.id)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        case .tooExpensive, .locked:
            break
        }
    }
}

private struct PreviewStage: View {
    let outfit: Equipped
    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(hex: 0xBFE3FF), Color(hex: 0xEAF6FF)], startPoint: .top, endPoint: .bottom)
            Ellipse().fill(Color(hex: 0x9ED088)).frame(height: 70).offset(y: 34).scaleEffect(x: 1.6)
            Ellipse().fill(.black.opacity(0.1)).frame(width: 110, height: 14).offset(y: -18)
            WolfView(mood: .walking, outfit: outfit)
                .padding(.top, 16)
                .padding(.bottom, 22)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

private struct SlotPicker: View {
    @Binding var slot: Slot
    @Environment(AppModel.self) private var model
    @Namespace private var ns

    private let sample: [Slot: String] = [.head: "head_cap", .shirt: "shirt_white", .shoes: "shoes_canvas"]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Slot.allCases) { s in
                let on = s == slot
                Button {
                    withAnimation(.snappy) { slot = s }
                } label: {
                    HStack(spacing: 6) {
                        if let item = model.config.item(sample[s]) {
                            ItemIconView(item: item).frame(width: 26, height: 22)
                        }
                        Text(s.title).font(.rounded(15, on ? .bold : .medium))
                    }
                    .foregroundStyle(on ? Palette.ink : Palette.inkSoft)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if on {
                            Capsule().fill(.white).shadow(color: .black.opacity(0.08), radius: 4, y: 1)
                                .matchedGeometryEffect(id: "slot", in: ns)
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

private struct ItemCard: View {
    let item: Item
    let state: WardrobeView.ItemState
    let selected: Bool

    var body: some View {
        VStack(spacing: 6) {
            ItemIconView(item: item)
                .frame(height: 58)
                .padding(.top, 10)
                .opacity(state == .locked ? 0.45 : 1)
            Text(item.name)
                .font(.rounded(12, .semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(height: 30)
            footer
                .frame(height: 22)
                .padding(.bottom, 8)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(selected ? Palette.accent : Palette.rarity(item.rarity).opacity(0.55), lineWidth: selected ? 2.5 : 1.5)
        )
        .overlay(alignment: .topLeading) {
            Circle().fill(Palette.rarity(item.rarity)).frame(width: 8, height: 8).padding(9)
        }
        .scaleEffect(selected ? 1.03 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private var footer: some View {
        switch state {
        case .equipped:
            Label {
                Text("Надето").font(.rounded(12, .bold))
            } icon: {
                GlyphView(kind: .check, size: 11)
            }
            .labelStyle(.titleAndIcon)
            .foregroundStyle(Palette.success)
        case .owned:
            Text("Есть").font(.rounded(12, .bold)).foregroundStyle(Palette.inkSoft)
        case .locked:
            HStack(spacing: 4) {
                GlyphView(kind: .lock, size: 11)
                Text("День 7").font(.rounded(12, .bold))
            }
            .foregroundStyle(Palette.rarity(.epic))
        case .affordable, .tooExpensive:
            HStack(spacing: 4) {
                CoinView(size: 14)
                Text(Format.number(item.price)).font(.rounded(13, .bold)).monospacedDigit()
            }
            .foregroundStyle(state == .affordable ? Palette.ink : Palette.inkSoft)
        }
    }
}

private struct ActionBar: View {
    let item: Item
    let state: WardrobeView.ItemState
    let busy: Bool
    let perform: () async -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.rounded(16, .bold)).foregroundStyle(Palette.ink).lineLimit(1)
                Text(item.rarity.title).font(.rounded(13, .semibold)).foregroundStyle(Palette.rarity(item.rarity))
            }
            Spacer(minLength: 8)
            Button {
                Task { await perform() }
            } label: {
                Group {
                    if busy { ProgressView().tint(.white) } else { label }
                }
                .font(.rounded(15, .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(height: 44)
                .background(color, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!enabled || busy)
        }
        .padding(12)
        .padding(.leading, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }

    private var enabled: Bool {
        switch state {
        case .tooExpensive, .locked: false
        default: true
        }
    }

    private var color: Color {
        switch state {
        case .equipped: Palette.inkSoft
        case .owned: Palette.success
        case .affordable: Palette.accent
        case .tooExpensive, .locked: Color(hex: 0xC3C8D1)
        }
    }

    @ViewBuilder private var label: some View {
        switch state {
        case .equipped: Text("Снять")
        case .owned: Text("Надеть")
        case .affordable:
            HStack(spacing: 6) { Text("Купить за"); CoinView(size: 16); Text(Format.number(item.price)) }
        case .tooExpensive(let missing):
            HStack(spacing: 4) { Text("Ещё"); CoinView(size: 15); Text(Format.number(missing)) }
        case .locked: Text("Неделя волка")
        }
    }
}
