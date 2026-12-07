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
        return AnyView(content.modifier(DebugMenuHost()))
        #else
        return AnyView(content)
        #endif
    }

    private var content: some View {
        ZStack(alignment: .top) {
            switch model.phase {
            case .loading:
                Palette.paper.ignoresSafeArea()
            case .onboarding:
                OnboardingView()
                    #if DEBUG
                    .overlay(alignment: .top) {
                        if model.serverUnreachable { ServerUnreachableCard().padding(.top, 60) }
                    }
                    #endif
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

#if DEBUG
/// Presents the debug menu from Profile → Отладка or a shake.
private struct DebugMenuHost: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model
        content
            .onShake { presentFromShake() }
            .fullScreenCover(isPresented: $model.showDebugMenu) {
                DebugMenuView().environment(model)
            }
            .onAppear {
                // Shake is reserved for the debug menu; don't pop «Undo typing» alerts in text fields.
                UIApplication.shared.applicationSupportsShakeToEdit = false
            }
    }

    /// The root `.fullScreenCover` can't appear over an open sheet, so in that case present the menu
    /// from the topmost view controller instead of failing silently.
    private func presentFromShake() {
        guard !model.showDebugMenu else { return }
        let root = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
            .first
        guard let root, var top = root.presentedViewController else {
            model.showDebugMenu = true
            return
        }
        while let next = top.presentedViewController { top = next }
        // Already showing a debug menu somewhere in the chain → nothing to do.
        var vc: UIViewController? = top
        while let current = vc {
            if current is DebugMenuHostingController { return }
            vc = current.presentingViewController
        }
        let host = DebugMenuHostingController(rootView: AnyView(EmptyView()))
        host.rootView = AnyView(DebugMenuView(onClose: { [weak host] in host?.dismiss(animated: true) }).environment(model))
        host.modalPresentationStyle = .fullScreen
        top.present(host, animated: true)
    }
}

/// Marks a debug menu presented over a sheet (see `DebugMenuHost.presentFromShake`).
private final class DebugMenuHostingController: UIHostingController<AnyView> {}

/// DEBUG: onboarding couldn't reach the server — offer the on-device backend.
private struct ServerUnreachableCard: View {
    @Environment(AppModel.self) private var model
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Сервер недоступен").font(.rounded(16, .bold)).foregroundStyle(Palette.ink)
            Text("Для отладки можно работать без бэкенда: данные будут храниться на устройстве.")
                .font(.rounded(13, .medium)).foregroundStyle(Palette.inkSoft)
            HStack {
                Button {
                    Task { working = true; await model.continueOnboardingLocally(); working = false }
                } label: {
                    if working { ProgressView() } else { Text("Включить локальный режим") }
                }
                .font(.rounded(14, .bold))
                .disabled(working)
                Spacer()
                Button("Отладка") { model.showDebugMenu = true }.font(.rounded(14, .semibold))
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.horizontal, 16)
    }
}
#endif
