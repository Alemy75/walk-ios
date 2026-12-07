#if DEBUG
import SwiftUI
import UIKit

/// Developer tools. Opened from Profile → Отладка or by shaking the device (simulator: Device → Shake).
struct DebugMenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismissAction
    /// Set when presented from UIKit (shake over a sheet); otherwise the SwiftUI dismiss is used.
    var onClose: (() -> Void)?

    @State private var serverURL = ""
    @State private var connection: String?
    @State private var checking = false
    @State private var todaySteps: Double = 0
    @State private var pastSteps: [String: Int] = [:]
    @State private var showJSON = false
    @State private var showGallery = false
    @State private var confirmReset = false
    @State private var info: String?

    private let quickSteps = [0, 999, 1000, 4999, 5000, 12000]
    private var isLocal: Bool { model.backendMode == .local }

    private func dismiss() {
        if let onClose { onClose() } else { dismissAction() }
    }

    var body: some View {
        NavigationStack {
            List {
                backendSection
                stepsSection
                wolfSection
                localSection
                notificationsSection
                accountSection
                networkSection
            }
            .font(.rounded(16, .medium))
            .scrollContentBackground(.hidden)
            .pageBackground()
            .navigationTitle("Отладка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }.font(.rounded(16, .bold))
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let info {
                    NoticeBanner(text: info)
                        .padding(.bottom, 8)
                        .task(id: info) {
                            try? await Task.sleep(for: .seconds(2))
                            withAnimation { self.info = nil }
                        }
                }
            }
            .animation(.snappy, value: info)
        }
        .onAppear {
            serverURL = model.apiBaseURL
            loadSteps()
        }
        .sheet(isPresented: $showJSON) { LocalStateJSONView(json: model.localBackend.debugStateJSON()) }
        .sheet(isPresented: $showGallery) { ArtGallery() }
        .confirmationDialog("Сбросить локальные данные?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Сбросить всё", role: .destructive) {
                Task {
                    await model.resetLocalData()
                    dismiss()
                }
            }
        } message: {
            Text("Удалятся все локальные аккаунты, шаги, монеты и стая. Данные сервера не затрагиваются.")
        }
    }

    // MARK: 1. Бэкенд

    private var backendSection: some View {
        Section {
            Picker("Режим", selection: Binding(
                get: { model.backendMode },
                set: { mode in Task { await model.switchBackend(to: mode); loadSteps() } }
            )) {
                ForEach(BackendMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            HStack {
                TextField("http://<имя-мака>.local:8080", text: $serverURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit(applyURL)
                Button("Применить", action: applyURL)
                    .font(.rounded(15, .bold))
                    .disabled(serverURL == model.apiBaseURL)
            }

            Button {
                Task { await checkConnection() }
            } label: {
                HStack {
                    Text("Проверить соединение")
                    Spacer()
                    if checking { ProgressView() } else if let connection { Text(connection).foregroundStyle(Palette.inkSoft) }
                }
            }
            .disabled(checking)
        } header: {
            Text("Бэкенд")
        } footer: {
            Text("«Локально» — сервер не нужен: правила игры работают на устройстве, данные в walk-local.json. Аккаунты сервера и локальный хранятся раздельно.")
        }
    }

    private func applyURL() {
        model.apiBaseURL = serverURL
        info = "Адрес сервера сохранён"
        if model.backendMode == .remote { Task { await model.refresh(force: true) } }
    }

    private func checkConnection() async {
        checking = true
        defer { checking = false }
        let url = URL(string: serverURL.trimmingCharacters(in: .whitespaces)) ?? URL(string: model.apiBaseURL)!
        let client = APIClient(baseURL: url)
        let started = Date()
        do {
            _ = try await client.config()
            connection = "OK · \(Int(Date().timeIntervalSince(started) * 1000)) мс"
        } catch {
            connection = "Ошибка: \(model.message(for: error))"
        }
    }

    // MARK: 2. Шаги

    private var stepsSection: some View {
        Section {
            Toggle("Тестовые шаги", isOn: Binding(get: { model.useMockSteps }, set: { model.useMockSteps = $0; loadSteps() }))
            if model.useMockSteps {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Сегодня: \(Format.number(Int(todaySteps)))").monospacedDigit()
                    Slider(value: $todaySteps, in: 0...30000, step: 100) { editing in
                        if !editing { setToday(Int(todaySteps)) }
                    }
                    // Wraps instead of scrolling so every preset is visible on narrow phones.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 6)], spacing: 6) {
                        ForEach(quickSteps, id: \.self) { n in
                            Button { setToday(n) } label: {
                                Text(Format.number(n)).frame(maxWidth: .infinity)
                            }
                            .font(.rounded(13, .bold))
                            .buttonStyle(.bordered)
                        }
                    }
                }
                ForEach(1..<7, id: \.self) { back in
                    let key = DebugStepsProvider.dateKey(daysBack: back)
                    HStack {
                        Text(key).foregroundStyle(Palette.inkSoft).monospacedDigit()
                        Spacer()
                        TextField("шаги", value: Binding(
                            get: { pastSteps[key] ?? 0 },
                            set: { v in
                                pastSteps[key] = v
                                DebugStepsProvider.set(v, for: key)
                            }
                        ), format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 110)
                    }
                }
            }
            Button("Синхронизировать сейчас") {
                Task {
                    model.notice = nil
                    await model.refresh(force: true)
                    if !surfaceModelError() { info = "Синхронизировано" }
                }
            }
        } header: {
            Text("Шаги")
        } footer: {
            Text("Синк отправляет последние 7 дней. На сервере шаги за день только растут: уменьшение не применится (в локальном режиме — тоже, как на сервере).")
        }
    }

    private func loadSteps() {
        todaySteps = Double(DebugStepsProvider.steps(for: DayKey.today(), isToday: true))
        var past: [String: Int] = [:]
        for back in 1..<7 {
            let key = DebugStepsProvider.dateKey(daysBack: back)
            past[key] = DebugStepsProvider.steps(for: key, isToday: false)
        }
        pastSteps = past
    }

    private func setToday(_ n: Int) {
        todaySteps = Double(n)
        DebugStepsProvider.set(n, for: DayKey.today())
        Task { await model.refresh(force: true) }
    }

    // MARK: 3. Волк

    private var wolfSection: some View {
        Section {
            Picker("Состояние", selection: Binding(get: { model.moodOverride }, set: { model.setMoodOverride($0) })) {
                Text("Авто").tag(WolfMood?.none)
                Text("Спит").tag(WolfMood?.some(.sleeping))
                Text("Грустит").tag(WolfMood?.some(.sad))
                Text("Идёт").tag(WolfMood?.some(.walking))
                Text("Бежит").tag(WolfMood?.some(.running))
            }
            Picker("Час", selection: Binding(get: { model.hourOverride }, set: { model.setHourOverride($0) })) {
                Text("Авто").tag(Int?.none)
                ForEach(0..<24, id: \.self) { h in Text(String(format: "%02d:00", h)).tag(Int?.some(h)) }
            }
        } header: {
            Text("Волк")
        } footer: {
            Text("Только на этом устройстве: меняет вид волка и неба на Главной, не данные. Пока включено — на Главной значок DEBUG.")
        }
    }

    // MARK: 4. Локальные данные

    private var localSection: some View {
        Section {
            if isLocal, let warning = model.localBackend.recoveredFromCorruptFile {
                Label {
                    Text(warning).font(.rounded(13, .medium)).foregroundStyle(Palette.danger)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.danger)
                }
            }
            HStack {
                Button("+100 монет") { local("Начислено 100") { try $0.debugCredit(100) } }
                    .buttonStyle(.borderless)
                Spacer()
                Button("+1 000 монет") { local("Начислено 1 000") { try $0.debugCredit(1000) } }
                    .buttonStyle(.borderless)
            }
            Button("Выдать все предметы") { local("Все предметы в гардеробе") { try $0.debugGrantAllItems() } }
            Button("Сбросить подарок дня") { local("Подарок снова доступен") { try $0.debugResetDailyReward() } }
            Button {
                Task {
                    await model.advanceDebugDay()
                    loadSteps()
                    info = "Сегодня \(DayKey.today())"
                }
            } label: {
                HStack {
                    Text("Следующий день")
                    Spacer()
                    Text(DayKey.debugDayOffset == 0 ? DayKey.today() : "\(DayKey.today()) (+\(DayKey.debugDayOffset))")
                        .foregroundStyle(Palette.inkSoft).monospacedDigit()
                }
            }
            if DayKey.debugDayOffset != 0 {
                Button("Вернуть сегодняшнюю дату") {
                    Task { await model.resetDebugDay(); loadSteps() }
                }
            }
            Button("Сбросить серию") { local("Серия сброшена") { try $0.debugResetStreak(today: DayKey.today()) } }
            Button("Добавить входящую заявку в друзья") {
                Task {
                    model.notice = nil
                    var name: String?
                    await model.localDebug { name = try $0.debugAddIncomingRequest() }
                    if !surfaceModelError(), let name { info = "Заявка от \(name) — см. «Стая»" }
                }
            }
            Button("Показать JSON состояния") { showJSON = true }
            Button("Сбросить локальные данные", role: .destructive) { confirmReset = true }
        } header: {
            Text("Локальные данные")
        } footer: {
            Text(isLocal ? "Монеты начисляются через журнал, как на сервере." : "Доступно только в локальном режиме.")
        }
        .disabled(!isLocal)
    }

    private func local(_ done: String, _ action: @escaping (LocalBackend) throws -> Void) {
        Task {
            model.notice = nil
            await model.localDebug(action)
            if !surfaceModelError() { info = done }
        }
    }

    /// `AppModel` reports failures via `notice`, which sits under this full-screen cover:
    /// move it into the menu's own banner. Returns true if there was an error.
    @discardableResult
    private func surfaceModelError() -> Bool {
        guard let notice = model.notice else { return false }
        info = "Ошибка: \(notice)"
        model.notice = nil
        return true
    }

    // MARK: 5. Уведомления

    private var notificationsSection: some View {
        Section {
            Button("Напоминание о цели через 5 с") { Task { await notify(.goal) } }
            Button("Напоминание о подарке через 5 с") { Task { await notify(.gift) } }
        } header: {
            Text("Уведомления")
        }
    }

    private func notify(_ kind: DebugNotifications.Kind) async {
        info = await DebugNotifications.send(kind) ? "Придёт через 5 секунд" : "Уведомления запрещены в Настройках"
    }

    // MARK: 6. Аккаунт

    private var accountSection: some View {
        Section {
            LabeledContent("User ID") {
                Text(model.me?.id ?? "—").font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
            }
            LabeledContent("Режим", value: model.backendMode.title)
            LabeledContent("Токен", value: model.api.token == nil ? "нет" : "есть")
            Button("Выйти (локально)") {
                model.signOutLocally()
                dismiss()
            }
            Button("Галерея арта") { showGallery = true }
        } header: {
            Text("Аккаунт")
        } footer: {
            Text("«Выйти» забывает сессию и id устройства на телефоне — следующий вход создаст новый аккаунт. Данные на сервере не удаляются.")
        }
    }

    // MARK: 7. Сеть

    private var networkSection: some View {
        Section {
            let entries = NetworkLog.shared.entries
            if entries.isEmpty {
                Text("Запросов пока не было").foregroundStyle(Palette.inkSoft)
            } else {
                ForEach(entries) { NetworkRow(entry: $0) }
                Button("Очистить", role: .destructive) { NetworkLog.shared.clear() }
            }
        } header: {
            Text("Сеть · последние \(NetworkLog.capacity)")
        } footer: {
            Text("Только запросы к серверу. Локальный режим в сеть не ходит.")
                .padding(.bottom, 20)
        }
    }
}

private struct NetworkRow: View {
    let entry: NetworkLog.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(entry.method).font(.system(size: 12, weight: .bold, design: .monospaced))
                Text(entry.path).font(.system(size: 12, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                Spacer()
                Text(entry.status.map(String.init) ?? "ERR")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(entry.ok ? Palette.success : Palette.danger)
            }
            HStack {
                Text(entry.at, format: .dateTime.hour().minute().second())
                Text("\(Int(entry.duration * 1000)) мс")
                if let error = entry.error { Text(error).lineLimit(1) }
            }
            .font(.system(size: 11)).foregroundStyle(Palette.inkSoft)
        }
    }
}

/// Read-only dump of `walk-local.json`.
private struct LocalStateJSONView: View {
    let json: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView([.vertical, .horizontal]) {
                Text(json)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Локальное состояние")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Копировать") { UIPasteboard.general.string = json }
                }
            }
        }
    }
}
#endif
