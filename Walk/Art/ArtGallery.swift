#if DEBUG
import SwiftUI

/// Debug screen with every mood and item. Launch with the `-artGallery` argument.
struct ArtGallery: View {
    let config = AppConfig.fallback
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                LazyVGrid(columns: [GridItem(), GridItem()]) {
                    ForEach(WolfMood.allCases) { m in
                        WolfView(mood: m, outfit: .none).frame(height: 190).background(Color(hex: 0xDDEFFF))
                    }
                    ForEach(Array(config.items.enumerated()), id: \.element.id) { i, item in
                        WolfView(mood: WolfMood.allCases[i % WolfMood.allCases.count], outfit: Equipped(head: item.id))
                            .frame(height: 190).background(Color(hex: 0xDDEFFF))
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(), count: 5)) {
                    ForEach(config.items) { ItemIconView(item: $0).frame(height: 50).background(.white) }
                    WolfAvatarView(equipped: Equipped(head: "head_cowboy"), size: 50)
                }
            }
            .padding(8)
        }
    }
}
#endif
