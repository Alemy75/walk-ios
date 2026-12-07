import SwiftUI
import UserNotifications

struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @State private var editingName = false
    @State private var newName = ""
    @State private var confirmDelete = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var remindersOn = ReminderScheduler.isEnabled
    /// Notifications are denied in Settings — the toggle can't turn them on by itself.
    @State private var remindersDenied = false
    /// Optimistic values while a PATCH is in flight (nil = show the server value).
    @State private var pendingGoal: Int?
    @State private var pendingHide: Bool?
    @State private var savingGoal = false
    @State private var savingHide = false

    var body: some View {
        List {
            if let me = model.me {
                Section {
                    HStack(spacing: 14) {
                        WolfAvatarView(equipped: me.equipped, size: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Button {
                                newName = me.username
                                editingName = true
                            } label: {
                                HStack(spacing: 6) {
                                    Text(me.username).font(.rounded(20, .bold)).foregroundStyle(Palette.ink)
                                    Image(systemName: "pencil")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Palette.inkSoft)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Имя: \(me.username)")
                            .accessibilityHint("Изменить имя в стае")
                            Text("Код стаи: \(me.friendCode)").font(.rounded(14, .medium)).foregroundStyle(Palette.inkSoft)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    HStack(spacing: 0) {
                        Stat(value: "\(me.streak)", label: Format.plural(me.streak, "день серии", "дня серии", "дней серии")) { FlameView(size: 18, lit: me.streak > 0) }
                        Divider().frame(height: 36)
                        Stat(value: Format.number(me.balance), label: Format.plural(me.balance, "монета", "монеты", "монет")) { CoinView(size: 18) }
                        Divider().frame(height: 36)
                        Stat(value: Format.number(model.todaySteps), label: "сегодня") { GlyphView(kind: .wolf, size: 16).foregroundStyle(Palette.inkSoft) }
                    }
                }

                Section("Цель на день") {
                    Picker("Шагов в день", selection: Binding(
                        get: { pendingGoal ?? me.dailyGoal },
                        set: { goal in saveGoal(goal) }
                    )) {
                        ForEach(model.config.dailyGoalOptions, id: \.self) { Text(Format.number($0)).tag($0) }
                    }
                    .font(.rounded(16, .medium))
                    .disabled(savingGoal)
                }

                Section {
                    Toggle("Напоминания", isOn: Binding(get: { remindersOn }, set: { setReminders($0) }))
                    if remindersDenied {
                        HStack {
                            Text("Уведомления выключены в Настройках")
                                .font(.rounded(14, .medium))
                                .foregroundStyle(Palette.inkSoft)
                            Spacer(minLength: 8)
                            Button("Открыть") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            }
                            .font(.rounded(14, .bold))
                            .buttonStyle(.borderless)
                        }
                    }
                    Toggle("Скрыть меня из мирового рейтинга", isOn: Binding(
                        get: { pendingHide ?? me.hideFromGlobal },
                        set: { saveHide($0) }
                    ))
                    .disabled(savingHide)
                } footer: {
                    Text("Напоминание в 19:30, если цель не выполнена, и в 10:00 — про подарок дня.")
                }
                .font(.rounded(16, .medium))
            }

            #if DEBUG
            Section("Для разработчика") {
                Button {
                    model.showDebugMenu = true
                } label: {
                    HStack {
                        Text("Отладка").foregroundStyle(Palette.ink)
                        Spacer()
                        Text(model.backendMode.title).foregroundStyle(Palette.inkSoft)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                }
                .font(.rounded(16, .medium))
            }
            #endif

            Section {
                Button("Удалить аккаунт", role: .destructive) { confirmDelete = true }
            } footer: {
                Text("Walk читает из Apple Health только количество шагов. Шаги и прогресс хранятся на сервере, чтобы работали рейтинги и стая.")
                    .padding(.bottom, 70)
            }
        }
        .scrollContentBackground(.hidden)
        .pageBackground()
        .safeAreaInset(edge: .top) {
            ScreenHeader(title: "Профиль") { EmptyView() }
                .padding(.bottom, 4)
                .background(Palette.paper)
        }
        .alert("Имя в стае", isPresented: $editingName) {
            TextField("Имя", text: $newName)
            Button("Сохранить") { Task { await model.updateProfile(ProfilePatch(username: newName.trimmingCharacters(in: .whitespaces))) } }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("3–20 символов: буквы, цифры, _")
        }
        .task(id: scenePhase) {
            // Re-check after returning from Settings.
            if scenePhase == .active { await syncReminderPermission() }
        }
        .confirmationDialog("Удалить аккаунт?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить навсегда", role: .destructive) { Task { await model.deleteAccount() } }
        } message: {
            Text("Монеты, предметы, серия и стая будут удалены без возможности восстановления.")
        }
    }
}

extension ProfileView {
    private func saveGoal(_ goal: Int) {
        guard !savingGoal, goal != model.me?.dailyGoal else { return }
        pendingGoal = goal
        savingGoal = true
        Task {
            _ = await model.updateProfile(ProfilePatch(dailyGoal: goal))
            // Success: `me` now has the new goal. Failure: fall back to the server value (notice is shown).
            pendingGoal = nil
            savingGoal = false
        }
    }

    private func saveHide(_ hide: Bool) {
        guard !savingHide, hide != model.me?.hideFromGlobal else { return }
        pendingHide = hide
        savingHide = true
        Task {
            _ = await model.updateProfile(ProfilePatch(hideFromGlobal: hide))
            pendingHide = nil
            savingHide = false
        }
    }

    private func setReminders(_ on: Bool) {
        remindersOn = on
        guard on else {
            ReminderScheduler.isEnabled = false
            remindersDenied = false
            model.scheduleReminders()
            return
        }
        Task {
            let granted = await ReminderScheduler.requestPermission()
            ReminderScheduler.isEnabled = granted
            remindersOn = granted
            withAnimation { remindersDenied = !granted }
            model.scheduleReminders()
        }
    }

    /// The toggle shows «on» only if reminders are enabled in the app *and* allowed by the system.
    private func syncReminderPermission() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let denied = status == .denied
        if denied, remindersOn {
            ReminderScheduler.isEnabled = false
            remindersOn = false
            remindersDenied = true
        }
        // Keep the hint only while it's still relevant.
        if !denied { remindersDenied = false }
    }
}

private struct Stat<Icon: View>: View {
    let value: String
    let label: String
    @ViewBuilder var icon: Icon
    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                icon
                Text(value).font(.rounded(20, .heavy)).monospacedDigit().foregroundStyle(Palette.ink)
            }
            Text(label).font(.rounded(12, .medium)).foregroundStyle(Palette.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}
