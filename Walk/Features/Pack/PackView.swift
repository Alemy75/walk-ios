import SwiftUI

/// «Стая»: leaderboards (pack / world) + friend requests + invites.
struct PackView: View {
    @Environment(AppModel.self) private var model
    @Binding var invite: PendingInvite?

    @State private var scope: LeaderboardScope = .friends
    @State private var period: LeaderboardPeriod = .week
    @State private var board: Leaderboard?
    /// Which scope/period `board` was loaded for: a board is shown only under its own key.
    @State private var boardKey: BoardKey?
    @State private var friends: FriendsResponse?
    @State private var loading = false
    @State private var loadError: String?
    @State private var showAdd = false
    @State private var pendingRemoval: UserSummary?
    @State private var busyRequests: Set<String> = []
    @State private var toast: AppModel.EarnedToast?

    private struct BoardKey: Hashable { let scope: LeaderboardScope; let period: LeaderboardPeriod }
    private var currentKey: BoardKey { BoardKey(scope: scope, period: period) }
    private var visibleBoard: Leaderboard? { boardKey == currentKey ? board : nil }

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
                        RequestsCard(users: incoming, busy: busyRequests, onAccept: accept, onDecline: decline)
                    }

                    if let board = visibleBoard, let key = boardKey {
                        if board.entries.isEmpty {
                            EmptyBoard()
                        } else {
                            LeaderboardList(board: board, removable: key.scope == .friends) { pendingRemoval = $0 }
                        }
                        if key.scope == .friends, board.entries.count <= 1 {
                            InviteCard(bonus: model.config.economy.friendBonus) { showAdd = true }
                        }
                        if key.scope == .global, let me = board.me, !board.entries.contains(where: \.isMe) {
                            MyPlaceRow(rank: me.rank, steps: me.steps)
                        }
                    } else if let loadError, !loading {
                        LoadFailed(message: loadError) { Task { await load() } }
                    } else {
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
        .overlay(alignment: .top) {
            if let toast {
                EarnedPill(coins: toast.coins)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(toast.id)
            }
        }
        .animation(.snappy, value: toast)
        .task(id: currentKey) { await load() }
        .sheet(isPresented: $showAdd, onDismiss: { Task { await load() } }) {
            AddFriendSheet(prefill: invite?.code)
                .onDisappear { invite = nil }
        }
        .confirmationDialog(
            "Убрать \(pendingRemoval?.username ?? "") из стаи?",
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            titleVisibility: .visible,
            presenting: pendingRemoval
        ) { user in
            Button("Убрать", role: .destructive) { remove(user) }
        } message: { _ in
            Text("Его можно будет снова позвать по коду.")
        }
        .onChange(of: invite) { _, new in if new != nil { showAdd = true } }
        .onAppear { if invite != nil { showAdd = true } }
        .onChange(of: model.earned) { _, new in
            guard let new else { return }
            toast = new
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            Task {
                try? await Task.sleep(for: .seconds(2))
                if toast?.id == new.id { toast = nil }
            }
        }
    }

    private func load() async {
        let key = currentKey
        loading = true
        defer { loading = false }
        let today = DayKey.today()
        do {
            async let b = model.api.leaderboard(scope: key.scope, period: key.period, today: today)
            async let f = model.api.friends(today: today)
            let (lb, fr) = try await (b, f)
            guard !Task.isCancelled, key == currentKey else { return }
            withAnimation(.snappy) {
                board = lb
                boardKey = key
                friends = fr
                loadError = nil
            }
        } catch is CancellationError {
            // Scope/period switched or the view went away — not an error.
        } catch {
            guard !Task.isCancelled, key == currentKey else { return }
            if visibleBoard == nil {
                loadError = model.message(for: error)
            } else {
                model.notice = model.message(for: error)
            }
        }
    }

    private func accept(_ user: UserSummary) {
        guard !busyRequests.contains(user.id) else { return }
        busyRequests.insert(user.id)
        Task {
            defer { busyRequests.remove(user.id) }
            do {
                let r = try await model.api.acceptFriend(user.id)
                model.applyServerMe(r.me, awards: r.awards)
                await load()
            } catch {
                model.notice = model.message(for: error)
            }
        }
    }

    private func decline(_ user: UserSummary) {
        guard !busyRequests.contains(user.id) else { return }
        busyRequests.insert(user.id)
        Task {
            defer { busyRequests.remove(user.id) }
            do {
                try await model.api.declineFriend(user.id)
                await load()
            } catch {
                model.notice = model.message(for: error)
            }
        }
    }

    private func remove(_ user: UserSummary) {
        Task {
            do {
                try await model.api.removeFriend(user.id)
                await load()
            } catch {
                model.notice = model.message(for: error)
            }
        }
    }
}

private struct EmptyBoard: View {
    var body: some View {
        Text("Пока никого нет")
            .font(.rounded(15, .semibold))
            .foregroundStyle(Palette.inkSoft)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct LoadFailed: View {
    let message: String
    let retry: () -> Void
    var body: some View {
        VStack(spacing: 8) {
            Text("Не удалось загрузить").font(.rounded(16, .bold)).foregroundStyle(Palette.ink)
            Text(message).font(.rounded(13, .medium)).foregroundStyle(Palette.inkSoft).multilineTextAlignment(.center)
            Button("Повторить", action: retry)
                .font(.rounded(15, .bold))
                .buttonStyle(.bordered)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.top, 12)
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
                    if entry.isMe { Text("это ты").font(.rounded(12, .medium)).foregroundStyle(Palette.accent) }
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
            Text("Твоё место: \(rank)").font(.rounded(15, .bold))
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
    let busy: Set<String>
    let onAccept: (UserSummary) -> Void
    let onDecline: (UserSummary) -> Void

    var body: some View {
        Card {
            Text("Хотят в твою стаю").font(.rounded(15, .bold)).foregroundStyle(Palette.ink)
            ForEach(users) { u in
                HStack(spacing: 12) {
                    WolfAvatarView(equipped: u.equipped, size: 36)
                    Text(u.username).font(.rounded(15, .semibold)).foregroundStyle(Palette.ink)
                    Spacer()
                    if busy.contains(u.id) {
                        ProgressView().frame(width: 36, height: 36)
                    } else {
                        IconButton(glyph: .close, tint: Palette.inkSoft) { onDecline(u) }.accessibilityLabel("Отклонить")
                        IconButton(glyph: .check, tint: .white, background: Palette.success) { onAccept(u) }.accessibilityLabel("Принять")
                    }
                }
            }
        }
    }
}

private struct InviteCard: View {
    let bonus: Int
    let action: () -> Void
    var body: some View {
        Card {
            HStack(spacing: 14) {
                WolfAvatarView(equipped: .none, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Вместе веселее").font(.rounded(17, .bold)).foregroundStyle(Palette.ink)
                    Text("Позови друзей — каждому по \(Format.coins(bonus))").font(.rounded(14, .medium)).foregroundStyle(Palette.inkSoft)
                }
            }
            Button("Позвать в стаю", action: action).buttonStyle(PrimaryButtonStyle())
        }
    }
}

struct AddFriendSheet: View {
    @Environment(AppModel.self) private var model
    var prefill: String?
    @State private var code = ""
    @State private var sending = false
    @State private var result: String?
    @State private var error: String?
    @State private var copied = false
    @FocusState private var codeFocused: Bool

    var body: some View {
        VStack(spacing: 18) {
            Text("Позвать в стаю").font(.rounded(22, .heavy)).foregroundStyle(Palette.ink).padding(.top, 22)

            if let me = model.me {
                VStack(spacing: 10) {
                    Text("Твой код").font(.rounded(13, .semibold)).foregroundStyle(Palette.inkSoft)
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
                    .focused($codeFocused)
                    .submitLabel(.send)
                    .onSubmit { if canSend { Task { await send() } } }
                    .padding(.vertical, 12)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .onChange(of: code) { _, v in
                        let clean = String(v.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(8))
                        if clean != code { code = clean }
                        if !clean.isEmpty { error = nil }
                    }
                // Right under the field, so it stays visible above the keyboard on small phones.
                InlineError(text: error)
                Button {
                    Task { await send() }
                } label: {
                    if sending { ProgressView().tint(.white) } else { Text("Добавить") }
                }
                .buttonStyle(PrimaryButtonStyle(enabled: code.count >= 4))
                .disabled(!canSend)
                if let result {
                    Text(result).font(.rounded(14, .semibold)).foregroundStyle(Palette.success)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .animation(.snappy, value: error)
        .fittedSheet(expandable: true)
        .scrollDismissesKeyboard(.interactively)
        .onAppear { if let prefill { code = prefill } }
    }

    private var canSend: Bool { code.count >= 4 && !sending }

    private func send() async {
        sending = true
        defer { sending = false }
        error = nil
        result = nil
        do {
            let r = try await model.api.requestFriend(code: code)
            model.applyServerMe(r.me, awards: r.awards)
            let coins = r.awards.reduce(0) { $0 + $1.coins }
            if r.status == "accepted" {
                result = coins > 0 ? "Вы теперь в одной стае! +\(Format.coins(coins))" : "Вы теперь в одной стае!"
            } else {
                result = "Заявка отправлена"
            }
            code = ""
            codeFocused = false
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch is CancellationError {
        } catch {
            self.error = model.message(for: error)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}
