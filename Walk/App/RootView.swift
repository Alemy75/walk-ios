import SwiftUI

enum AppTab: Hashable, CaseIterable {
    case home, wardrobe, pack, profile

    var title: String {
        switch self {
        case .home: "Волк"
        case .wardrobe: "Гардероб"
        case .pack: "Стая"
        case .profile: "Профиль"
        }
    }

    var glyph: Glyph.Kind {
        switch self {
        case .home: .wolf
        case .wardrobe: .hanger
        case .pack: .trophy
        case .profile: .person
        }
    }
}

/// Opened from `walk://invite/<CODE>` links.
struct PendingInvite: Identifiable, Equatable { let code: String; var id: String { code } }

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: AppTab = .home
    @State private var invite: PendingInvite?

    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-artGallery") { return AnyView(ArtGallery()) }
        #endif
        return AnyView(content)
    }

    private var content: some View {
        ZStack(alignment: .top) {
            switch model.phase {
            case .loading:
                Palette.paper.ignoresSafeArea()
            case .onboarding:
                OnboardingView()
            case .ready:
                main
            }

            if let notice = model.notice {
                NoticeBanner(text: notice)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: notice) {
                        try? await Task.sleep(for: .seconds(3))
                        withAnimation { model.notice = nil }
                    }
                    .onTapGesture { withAnimation { model.notice = nil } }
                    .zIndex(10)
            }
        }
        .animation(.snappy, value: model.notice)
        .task { await model.start() }
        .onChange(of: model.phase) { _, phase in
            // A fresh account (e.g. after deletion) always lands on the wolf.
            if phase == .onboarding { tab = .home }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refresh(force: true) } }
        }
        .onOpenURL { url in
            // walk://invite/ABC123
            guard url.scheme == "walk", url.host() == "invite", let code = url.pathComponents.last, code != "/" else { return }
            invite = PendingInvite(code: code.uppercased())
            tab = .pack
        }
    }

    private var main: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .home: HomeView()
                case .wardrobe: WardrobeView()
                case .pack: PackView(invite: $invite)
                case .profile: ProfileView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            TabBar(selection: $tab)
                .padding(.bottom, 4)
        }
        // Live step updates while the app is open.
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                await model.refresh()
            }
        }
    }
}

/// Floating capsule tab bar — small, so the scene stays the hero.
struct TabBar: View {
    @Binding var selection: AppTab
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let selected = tab == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = tab }
                } label: {
                    HStack(spacing: 6) {
                        GlyphView(kind: tab.glyph, size: 20)
                        if selected {
                            Text(tab.title).font(.rounded(14, .bold)).lineLimit(1).fixedSize()
                        }
                    }
                    .foregroundStyle(selected ? .white : Palette.ink.opacity(0.7))
                    .padding(.horizontal, selected ? 14 : 13)
                    .frame(height: 44)
                    .background {
                        if selected { Capsule().fill(Palette.accent).matchedGeometryEffect(id: "tab", in: ns) }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(5)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.6), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }
}

extension View {
    /// Leaves room for the floating tab bar on scrollable screens.
    func tabBarInset() -> some View {
        safeAreaInset(edge: .bottom) { Color.clear.frame(height: 60) }
    }
}
