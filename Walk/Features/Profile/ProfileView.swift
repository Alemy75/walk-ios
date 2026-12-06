import SwiftUI

struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @State private var editingName = false
    @State private var newName = ""
    @State private var confirmDelete = false
    @State private var remindersOn = ReminderScheduler.isEnabled
    @State private var serverURL = ""
    @State private var mockSteps: Double = Double(UserDefaults.standard.object(forKey: MockStepsProvider.todayKey) as? Int ?? 3200)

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
                                Text(me.username).font(.rounded(20, .bold)).foregroundStyle(Palette.ink)
                            }
                            .buttonStyle(.plain)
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
                        get: { me.dailyGoal },
                        set: { goal in Task { await model.updateProfile(ProfilePatch(dailyGoal: goal)) } }
                    )) {
                        ForEach(model.config.dailyGoalOptions, id: \.self) { Text(Format.number($0)).tag($0) }
                    }
                    .font(.rounded(16, .medium))
                }

                Section {
                    Toggle("Напоминания", isOn: $remindersOn)
                        .onChange(of: remindersOn) { _, on in
                            ReminderScheduler.isEnabled = on
                            Task {
                                if on { _ = await ReminderScheduler.requestPermission() }
                                model.scheduleReminders()
                            }
                        }
                    Toggle("Скрыть меня из мирового рейтинга", isOn: Binding(
                        get: { me.hideFromGlobal },
                        set: { hide in Task { await model.updateProfile(ProfilePatch(hideFromGlobal: hide)) } }
                    ))
                } footer: {
                    Text("Напоминание в 19:30, если цель не выполнена, и в 10:00 — про подарок дня.")
                }
                .font(.rounded(16, .medium))
            }

            Section {
                TextField("http://<имя-мака>.local:8080", text: $serverURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { model.apiBaseURL = serverURL; Task { await model.refresh(force: true) } }
                Toggle("Тестовые шаги", isOn: Binding(get: { model.useMockSteps }, set: { model.useMockSteps = $0 }))
                if model.useMockSteps {
                    VStack(alignment: .leading) {
                        Text("Шагов сегодня: \(Format.number(Int(mockSteps)))").font(.rounded(15, .medium))
                        Slider(value: $mockSteps, in: 0...20000, step: 100) { editing in
                            if !editing {
                                UserDefaults.standard.set(Int(mockSteps), forKey: MockStepsProvider.todayKey)
                                Task { await model.refresh(force: true) }
                            }
                        }
                    }
                }
                Button("Синхронизировать сейчас") { Task { await model.refresh(force: true) } }
            } header: {
                Text("Для разработчика")
            } footer: {
                Text("Адрес сервера — Return для применения. Тестовые шаги заменяют Apple Health.")
            }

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
        .onAppear { serverURL = model.apiBaseURL }
        .alert("Имя в стае", isPresented: $editingName) {
            TextField("Имя", text: $newName)
            Button("Сохранить") { Task { await model.updateProfile(ProfilePatch(username: newName.trimmingCharacters(in: .whitespaces))) } }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("3–20 символов: буквы, цифры, _")
        }
        .confirmationDialog("Удалить аккаунт?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить навсегда", role: .destructive) { Task { await model.deleteAccount() } }
        } message: {
            Text("Монеты, предметы, серия и стая будут удалены без возможности восстановления.")
        }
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
