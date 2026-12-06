import SwiftUI

/// «Неделя волка»: 7-day login calendar; day 7 gives the exclusive bandana once.
struct DailyRewardSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var claiming = false
    @State private var result: ClaimResponse?

    var body: some View {
        let state = model.me?.dailyReward
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text("Неделя волка").font(.rounded(24, .heavy)).foregroundStyle(Palette.ink)
                Text("Заходи каждый день — на 7-й ждёт эксклюзив")
                    .font(.rounded(14, .medium)).foregroundStyle(Palette.inkSoft)
            }
            .padding(.top, 20)

            if let state {
                calendar(state)
            }

            Spacer(minLength: 0)

            if let result {
                VStack(spacing: 4) {
                    Text("+\(result.award.coins) монет").font(.rounded(22, .heavy)).foregroundStyle(Palette.coinDark)
                    if result.grantedItemId != nil {
                        Text("Лунная бандана теперь твоя! Загляни в гардероб.")
                            .font(.rounded(14, .semibold)).foregroundStyle(Palette.rarity(.epic))
                    }
                }
                .transition(.scale.combined(with: .opacity))
                Button("Отлично") { dismiss() }.buttonStyle(PrimaryButtonStyle())
            } else if let state, state.canClaim {
                Button {
                    Task {
                        claiming = true
                        let r = await model.claimDailyReward()
                        claiming = false
                        if let r {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            withAnimation(.spring) { result = r }
                        }
                    }
                } label: {
                    if claiming { ProgressView().tint(.white) } else { Text("Забрать \(state.rewards[state.nextIndex]) монет") }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(claiming)
            } else {
                Button("Возвращайся завтра") { dismiss() }.buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .pageBackground()
    }

    private func calendar(_ s: DailyRewardState) -> some View {
        // After a full cycle that was finished today, show it complete; otherwise show progress.
        let claimed = s.claimedInCycle >= s.rewards.count && !s.claimedToday ? 0 : s.claimedInCycle
        let today = s.claimedToday ? claimed - 1 : claimed
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { i in dayCell(i, s, claimed: claimed, today: today) }
            }
            HStack(spacing: 10) {
                ForEach(4..<7, id: \.self) { i in dayCell(i, s, claimed: claimed, today: today) }
            }
        }
    }

    private func dayCell(_ i: Int, _ s: DailyRewardState, claimed: Int, today: Int) -> some View {
        let isClaimed = i < claimed
        let isToday = i == today
        let last = i == s.rewards.count - 1
        let exclusive = model.config.item(s.exclusiveItemId)
        return VStack(spacing: 4) {
            Text("День \(i + 1)").font(.rounded(11, .bold)).foregroundStyle(Palette.inkSoft)
            ZStack {
                if last, let exclusive, !s.exclusiveClaimed || isClaimed {
                    ItemIconView(item: exclusive).frame(width: 54, height: 40)
                } else {
                    CoinView(size: 26)
                }
                if isClaimed {
                    GlyphView(kind: .check, size: 16)
                        .foregroundStyle(.white)
                        .padding(4)
                        .background(Palette.success, in: Circle())
                        .offset(x: 16, y: 12)
                }
            }
            .frame(height: 40)
            Text("\(s.rewards[i])").font(.rounded(14, .heavy)).foregroundStyle(Palette.ink)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(last ? Palette.rarity(.epic).opacity(0.1) : Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isToday ? Palette.accent : .clear, lineWidth: 2)
        )
        .opacity(isClaimed && !isToday ? 0.55 : 1)
    }
}
