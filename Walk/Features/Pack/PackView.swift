import SwiftUI

/// «Стая»: leaderboards (pack / world) + friend requests + invites.
struct PackView: View {
    @Environment(AppModel.self) private var model
    @Binding var invite: PendingInvite?

    @State private var scope: LeaderboardScope = .friends
    @State private var period: LeaderboardPeriod = .week
    @State private var board: Leaderboard?
    @State private var friends: FriendsResponse?
    @State private var loading = false
    @State private var showAdd = false

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Стая") {
                IconButton(glyph: .plus, tint: .white, background: Palette.accent) { showAdd = true }
                    .accessibilityLabel("Добавить друга")
            }

            VStack(spacing: 10) {
                CapsulePicker(options: LeaderboardScope.allCases, selection: $scope) { $0.title }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(LeaderboardPeriod.allCases) { p in
                            Chip(title: p.title, selected: p == period) { withAnimation(.snappy) { period = p } }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ScrollView {
                VStack(spacing: 12) {
                    if let incoming = friends?.incoming, !incoming.isEmpty, scope == .friends {
                        RequestsCard(users: incoming, onAccept: accept, onDecline: decline)
                    }

                    if let board {
                        LeaderboardList(board: board, removable: scope == .friends, onRemove: remove)
                        if scope == .friends, board.entries.count <= 1 {
                            InviteCard { showAdd = true }
                        }
                        if scope == .global, let me = board.me, !board.entries.contains(where: \.isMe) {
                            MyPlaceRow(rank: me.rank, steps: me.steps)
                        }
                    } else if loading {
                        ProgressView().padding(.top, 40)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .refreshable { await load() }
            .tabBarInset()
        }
        .pageBackground()
        .task(id: "\(scope.rawValue)-\(period.rawValue)") { await load() }
        .sheet(isPresented: $showAdd, onDismiss: { Task { await load() } }) {
            AddFriendSheet(prefill: invite?.code)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .onDisappear { invite = nil }
        }
        .onChange(of: invite) { _, new in if new != nil { showAdd = true } }
        .onAppear { if invite != nil { showAdd = true } }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        let today = DayKey.today()
        do {
            async let b = model.api.leaderboard(scope: scope, period: period, today: today)
            async let f = model.api.friends(today: today)
            let (lb, fr) = try await (b, f)
            withAnimation(.snappy) {
                board = lb
                friends = fr
            }
        } catch {
            model.notice = model.message(for: error)
        }
    }

    private func accept(_ user: UserSummary) {
        Task {
            do {
                let r = try await model.api.acceptFriend(user.id)
                model.applyServerMe(r.me, awards: r.awards)
                await load()
            } catch { model.notice = model.message(for: error) }
        }
    }

    private func decline(_ user: UserSummary) {
        Task {
            try? await model.api.declineFriend(user.id)
            await load()
        }
    }

    private func remove(_ user: UserSummary) {
        Task {
            try? await model.api.removeFriend(user.id)
            await load()
        }
    }
}

private struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.rounded(14, selected ? .bold : .medium))
                .foregroundStyle(selected ? .white : Palette.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(selected ? Palette.ink : Color.white, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct LeaderboardList: View {
    let board: Leaderboard
    let removable: Bool
    let onRemove: (UserSummary) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(board.entries.enumerated()), id: \.element.id) { index, entry in
                Row(entry: entry)
                    .contextMenu {
                        if removable && !entry.isMe {
                            Button("Убрать из стаи", role: .destructive) { onRemove(entry.user) }
                        }
                    }
                if index < board.entries.count - 1 { Divider().padding(.leading, 66) }
            }
        }
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    struct Row: View {
        let entry: Leaderboard.Entry
        var body: some View {
            HStack(spacing: 12) {
                RankBadge(rank: entry.rank)
                WolfAvatarView(equipped: entry.user.equipped, size: 40, highlighted: entry.isMe)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.user.username).font(.rounded(16, .semibold)).foregroundStyle(Palette.ink).lineLimit(1)
                    if entry.isMe { Text("это вы").font(.rounded(12, .medium)).foregroundStyle(Palette.accent) }
                }
                Spacer()
                Text(Format.number(entry.steps)).font(.rounded(16, .bold)).monospacedDigit().foregroundStyle(Palette.ink)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(entry.isMe ? Palette.accent.opacity(0.07) : .clear)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct RankBadge: View {
    let rank: Int
    var body: some View {
        let colors: [Int: Color] = [1: Color(hex: 0xF5B82E), 2: Color(hex: 0xB8C0CC), 3: Color(hex: 0xD98B4E)]
        Text("\(rank)")
            .font(.rounded(14, .heavy))
            .monospacedDigit()
            .foregroundStyle(colors[rank] != nil ? .white : Palette.inkSoft)
            .frame(width: 28, height: 28)
            .background(Circle().fill(colors[rank] ?? Color(hex: 0xEDEFF3)))
    }
}

private struct MyPlaceRow: View {
    let rank: Int
    let steps: Int
    var body: some View {
        HStack {
            Text("Ваше место: \(rank)").font(.rounded(15, .bold))
            Spacer()
            Text(Format.steps(steps)).font(.rounded(15, .semibold)).monospacedDigit()
        }
        .foregroundStyle(Palette.ink)
        .padding(14)
        .background(Palette.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct RequestsCard: View {
    let users: [UserSummary]
    let onAccept: (UserSummary) -> Void
    let onDecline: (UserSummary) -> Void

    var body: some View {
        Card {
            Text("Хотят в вашу стаю").font(.rounded(15, .bold)).foregroundStyle(Palette.ink)
            ForEach(users) { u in
                HStack(spacing: 12) {
                    WolfAvatarView(equipped: u.equipped, size: 36)
                    Text(u.username).font(.rounded(15, .semibold)).foregroundStyle(Palette.ink)
                    Spacer()
                    IconButton(glyph: .close, tint: Palette.inkSoft) { onDecline(u) }.accessibilityLabel("Отклонить")
                    IconButton(glyph: .check, tint: .white, background: Palette.success) { onAccept(u) }.accessibilityLabel("Принять")
                }
            }
        }
    }
}

private struct InviteCard: View {
    let action: () -> Void
    var body: some View {
        Card {
            HStack(spacing: 14) {
                WolfAvatarView(equipped: .none, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Вместе веселее").font(.rounded(17, .bold)).foregroundStyle(Palette.ink)
                    Text("Позови друзей — каждому по 20 монет").font(.rounded(14, .medium)).foregroundStyle(Palette.inkSoft)
                }
            }
            Button("Позвать в стаю", action: action).buttonStyle(PrimaryButtonStyle())
        }
    }
}

struct AddFriendSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var prefill: String?
    @State private var code = ""
    @State private var sending = false
    @State private var result: String?
    @State private var copied = false

    var body: some View {
        VStack(spacing: 18) {
            Text("Позвать в стаю").font(.rounded(22, .heavy)).foregroundStyle(Palette.ink).padding(.top, 22)

            if let me = model.me {
                VStack(spacing: 10) {
                    Text("Ваш код").font(.rounded(13, .semibold)).foregroundStyle(Palette.inkSoft)
                    Text(me.friendCode)
                        .font(.system(size: 34, weight: .heavy, design: .monospaced))
                        .kerning(4)
                        .foregroundStyle(Palette.ink)
                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = me.friendCode
                            copied = true
                        } label: {
                            Label { Text(copied ? "Скопировано" : "Скопировать") } icon: { GlyphView(kind: copied ? .check : .copy, size: 15) }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        ShareLink(item: "Догоняй меня в Walk! Мой код стаи: \(me.friendCode)\nwalk://invite/\(me.friendCode)") {
                            Label { Text("Поделиться") } icon: { GlyphView(kind: .share, size: 15) }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }

            VStack(spacing: 10) {
                TextField("Код друга", text: $code)
                    .font(.system(size: 22, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(.vertical, 12)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .onChange(of: code) { _, v in code = String(v.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(8)) }
                Button {
                    Task { await send() }
                } label: {
                    if sending { ProgressView().tint(.white) } else { Text("Добавить") }
                }
                .buttonStyle(PrimaryButtonStyle(enabled: code.count >= 4))
                .disabled(code.count < 4 || sending)
                if let result {
                    Text(result).font(.rounded(14, .semibold)).foregroundStyle(Palette.success)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .pageBackground()
        .onAppear { if let prefill { code = prefill } }
    }

    private func send() async {
        sending = true
        defer { sending = false }
        do {
            let r = try await model.api.requestFriend(code: code)
            model.applyServerMe(r.me, awards: r.awards)
            result = r.status == "accepted" ? "Вы теперь в одной стае!" : "Заявка отправлена"
            code = ""
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            model.notice = model.message(for: error)
        }
    }
}
