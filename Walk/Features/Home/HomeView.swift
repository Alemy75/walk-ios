import SwiftUI

/// Main screen: the scene is the hero; HUD is a thin top strip and a gift on the ground.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var jumpStartedAt: Double?
    @State private var showReward = false
    @State private var toast: AppModel.EarnedToast?

    /// A cached `me` from another day (e.g. after midnight offline) says nothing about today's gift — show it.
    private var giftAvailable: Bool { (model.me?.dailyReward.canClaim ?? false) || !model.meIsToday }

    var body: some View {
        GeometryReader { geo in
            let wolfWidth = min(geo.size.width * 0.58, 250)
            let groundY = geo.size.height * SceneArt.groundFraction

            ZStack(alignment: .top) {
                HomeSceneView(
                    mood: model.mood,
                    outfit: model.me?.equipped ?? .none,
                    wolfWidth: wolfWidth,
                    jumpStartedAt: jumpStartedAt
                )
                .contentShape(Rectangle())
                .onTapGesture { location in
                    // Tap near the wolf → hop.
                    if abs(location.x - geo.size.width / 2) < wolfWidth / 2, location.y > groundY - wolfWidth * 1.2, location.y < groundY + 20 {
                        jumpStartedAt = Date().timeIntervalSinceReferenceDate
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                }

                if model.me != nil, giftAvailable {
                    GiftOnGround(action: { showReward = true })
                        .position(x: geo.size.width * 0.86, y: groundY - 4)
                        .transition(.scale.combined(with: .opacity))
                }

                if let toast {
                    EarnedToastView(coins: toast.coins)
                        .position(x: geo.size.width / 2, y: groundY - wolfWidth * 1.25)
                        .id(toast.id)
                }

                HUD()

                #if DEBUG
                if model.hasDebugOverrides {
                    DebugBadge()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.leading, 12)
                        .padding(.bottom, 74)
                }
                #endif
            }
        }
        .ignoresSafeArea(.keyboard)
        .sheet(isPresented: $showReward) {
            DailyRewardSheet()
        }
        .onChange(of: model.earned) { _, new in
            guard let new else { return }
            toast = new
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            Task {
                try? await Task.sleep(for: .seconds(2))
                if toast?.id == new.id { toast = nil }
            }
        }
        .animation(.snappy, value: giftAvailable)
    }
}

private struct HUD: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                CoinBadge(balance: model.me?.balance ?? 0)
                Spacer()
                StreakBadge(streak: model.me?.streak ?? 0)
            }
            StepsGauge(steps: model.todaySteps, goal: model.dailyGoal, progress: model.goalProgress, caption: model.mood.caption)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }
}

/// Today's steps with a thin goal bar. Kept narrow so the sky stays visible.
private struct StepsGauge: View {
    let steps: Int
    let goal: Int
    let progress: Double
    let caption: String

    var body: some View {
        VStack(spacing: 6) {
            Text(Format.number(steps))
                .font(.rounded(44, .heavy))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText(value: Double(steps)))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.ink.opacity(0.1))
                    Capsule().fill(progress >= 1 ? Palette.success : Palette.accent)
                        .frame(width: max(8, geo.size.width * progress))
                }
            }
            .frame(width: 170, height: 6)
            Text(progress >= 1 ? "Цель выполнена · \(caption.lowercased())" : "из \(Format.number(goal)) · \(caption.lowercased())")
                .font(.rounded(13, .medium))
                .foregroundStyle(Palette.ink.opacity(0.7))
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .animation(.snappy, value: steps)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Сегодня \(Format.steps(steps)) из \(Format.number(goal)). \(caption)")
    }
}

private struct GiftOnGround: View {
    let action: () -> Void
    @State private var bounce = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                GiftBoxView(size: 52)
                    .offset(y: bounce ? -6 : 0)
                    .rotationEffect(.degrees(bounce ? -4 : 4))
                Text("Подарок")
                    .font(.rounded(11, .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Palette.danger, in: Capsule())
            }
        }
        .buttonStyle(.plain)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { bounce = true }
        }
        .accessibilityLabel("Подарок дня")
    }
}

private struct EarnedToastView: View {
    let coins: Int
    @State private var appeared = false
    @State private var rise = false

    var body: some View {
        HStack(spacing: 6) {
            CoinView(size: 26)
            Text("+\(coins)").font(.rounded(28, .heavy)).foregroundStyle(Palette.coinDark)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.white.opacity(0.9), in: Capsule())
        .shadow(color: .black.opacity(0.1), radius: 6, y: 2)
        .offset(y: rise ? -50 : 0)
        .opacity(rise ? 0 : 1)
        .scaleEffect(appeared ? 1 : 0.5)
        .onAppear {
            withAnimation(.spring(duration: 0.4, bounce: 0.5)) { appeared = true }
            withAnimation(.easeIn(duration: 1.0).delay(0.9)) { rise = true }
        }
        .accessibilityLabel("Получено \(Format.coins(coins))")
    }
}

#if DEBUG
/// Shows that debug overrides are on, so a forced mood or hour is never mistaken for a bug.
private struct DebugBadge: View {
    @Environment(AppModel.self) private var model

    private var details: String {
        var parts: [String] = []
        if model.backendMode == .local { parts.append("локально") }
        if DayKey.debugDayOffset != 0 { parts.append("день +\(DayKey.debugDayOffset)") }
        if model.moodOverride != nil { parts.append(model.mood.caption.lowercased()) }
        if let h = model.hourOverride { parts.append(String(format: "%02d:00", h)) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Button { model.showDebugMenu = true } label: {
            HStack(spacing: 5) {
                Text("DEBUG").font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Palette.danger, in: Capsule())
                    .foregroundStyle(.white)
                Text(details).font(.rounded(11, .semibold)).foregroundStyle(Palette.ink).lineLimit(1)
            }
            .padding(.horizontal, 6).padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Отладка: \(details)")
    }
}
#endif
