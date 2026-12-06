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
                    WolfView(mood: .walking, outfit: Equipped(head: "head_crown", shirt: "shirt_tuxedo", shoes: "shoes_gold")).frame(height: 190).background(Color(hex: 0xDDEFFF))
                    WolfView(mood: .running, outfit: Equipped(head: "head_viking", shirt: "shirt_jersey", shoes: "shoes_rocket")).frame(height: 190).background(Color(hex: 0xDDEFFF))
                    WolfView(mood: .sad, outfit: Equipped(head: "head_beanie", shirt: "shirt_hoodie", shoes: "shoes_hitops")).frame(height: 190).background(Color(hex: 0xDDEFFF))
                    WolfView(mood: .sleeping, outfit: Equipped(head: "head_moon_bandana", shirt: "shirt_striped", shoes: "shoes_slipons")).frame(height: 190).background(Color(hex: 0xDDEFFF))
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
