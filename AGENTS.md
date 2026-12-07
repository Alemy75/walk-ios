# AGENTS.md — walk-ios

iOS-клиент Walk: шаги из Apple Health → волк-маскот, монеты, гардероб, стая и рейтинги.
Продуктовые документы — в `../docs` (экономика и состояния волка: `../docs/06-economy-and-gamification.md`).
Контракт API — `docs/api.md` (копия из репозитория бэкенда, источник истины там).

## Стек
- Swift 6, SwiftUI, iOS 17+, XcodeGen (`project.yml`; `.xcodeproj` не коммитится).
- `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, approachable concurrency.
- Состояние — один `@Observable AppModel` в environment.
- Тесты — Swift Testing (`WalkTests/`).

## Структура
- `Walk/App` — `WalkApp`, `AppModel` (синк, покупки, экипировка, ошибки), `RootView` (фазы, таб-бар, диплинки `walk://invite/CODE`).
- `Walk/Core/API` — модели (зеркало контракта), протокол `WalkAPI` и его сетевая реализация `APIClient`.
- `Walk/Core/Local` — **только DEBUG**: `LocalBackend` — тот же `WalkAPI`, но правила игры считаются на устройстве, данные в `Application Support/walk-local.json`; 8 ботов для стаи и рейтинга.
- `Walk/Core/Health` — протокол `StepsProvider`, `HealthKitStepsProvider`, `MockStepsProvider`.
- `Walk/Core/Services` — `WolfMood`, `AppConfig.fallback`, `ReminderScheduler`.
- `Walk/Art` — **вся графика — заглушки на векторе** (Canvas + свои bezier-пути). Точка замены на картинки и покадровую анимацию:
  - `WolfArt` — персонаж (позы по состоянию, мимика, шапка на голове);
  - `ItemArt` — шапки и их иконки;
  - `SceneArt` — фон с параллаксом и сменой времени суток;
  - `Glyphs` — иконки UI, монета, огонёк, подарок;
  - `WolfViews` — `MotionClock` (плавный скролл и фаза шага), `WolfView`, `HomeSceneView`, аватар.
  - `ArtGallery` — только DEBUG, запуск с аргументом `-artGallery`.
- `Walk/Debug` — **только DEBUG**: отладочное меню (`DebugMenuView`), лог сети, тестовые шаги по дням, тестовые уведомления, встряхивание.
- `Walk/Features` — экраны: Home, Wardrobe (только шапки), Pack, Profile, Onboarding.
- `Walk/UI/Components.swift` — общие кнопки, пилюли, карточки.

## Арт-направление
Стиль «милые мультяшные животные ведут себя как люди»: волк ходит на двух лапах, у него есть мимика (брови, глаза, рот), формы — свои кривые, а не только примитивы. Сцена — главный элемент Главной; HUD маленький и не перекрывает волка.

## Отладка
- Меню «Отладка»: Профиль → «Для разработчика» → «Отладка», или встряхнуть устройство (симулятор: Device → Shake). Есть только в DEBUG-сборке.
- Режим бэкенда: «Сервер» или «Локально» (без бэкенда). Сессии, токены и кэш `me` у режимов раздельные.
- В меню: тестовые шаги за сегодня и 6 прошлых дней, принудительное состояние волка и час суток, монеты, «Следующий день» (сдвиг даты, только в локальном режиме и только с тестовыми шагами), сброс подарка и серии, заявка в друзья, JSON состояния, тестовые уведомления, лог сети.
- Если `walk-local.json` не читается, он переименовывается в `walk-local.corrupt-<время>.json`, а не перезаписывается.

## Команды
```bash
xcodegen generate
xcodebuild test -project Walk.xcodeproj -scheme Walk -destination 'platform=iOS Simulator,name=iPhone 17'
```
Перед завершением задачи сборка и тесты должны проходить.

## Инварианты
- Клиент **никогда** не считает баланс сам: показывает `me.balance` с сервера. Монеты выдаёт только сервер. Единственное исключение — `LocalBackend` в DEBUG-сборке; в Release его кода нет (`#if DEBUG`), а `BackendMode` всегда `.remote`.
- `LocalBackend` повторяет правила сервера один в один. Поменяли правило в `backend/` — поменяйте его в `Walk/Core/Local/LocalBackend.swift` и в `LocalBackendTests`.
- Ответ, пришедший после смены режима, выхода или более нового запроса, не применяется (`ResponseGate` в `AppModel`). Кэш `me` хранится вместе с днём, за который получен; кэш за другой день не показывает «сегодняшние» шаги.
- Шаги — только через `StepsProvider`; HealthKit читается `HKStatisticsCollectionQueryDescriptor` с `.cumulativeSum`, ручные записи (`HKMetadataKeyWasUserEntered`) отбрасываются.
- Синк шлёт последние 7 дней; сервер делает upsert и хранит максимум, поэтому шаги за день на экране не уменьшаются.
- Пороги состояний волка — из `config.wolfThresholds` (сервер), `AppConfig.fallback` — только запасной вариант.
- День — локальная дата пользователя (`DayKey`), часовой пояс отправляется на сервер.
- Health-данные не уходят в аналитику/рекламу и не хранятся в iCloud.
- Изменили API — обновите `docs/api.md` здесь и в бэкенде.
