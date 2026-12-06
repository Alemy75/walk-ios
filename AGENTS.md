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
- `Walk/Core/API` — модели (зеркало контракта) и `APIClient`.
- `Walk/Core/Health` — протокол `StepsProvider`, `HealthKitStepsProvider`, `MockStepsProvider`.
- `Walk/Core/Services` — `WolfMood`, `AppConfig.fallback`, `ReminderScheduler`.
- `Walk/Art` — **вся графика — заглушки на векторе** (Canvas + свои bezier-пути). Точка замены на картинки и покадровую анимацию:
  - `WolfArt` — персонаж (позы по состоянию, мимика, одежда на теле);
  - `ItemArt` — шапки, футболки, обувь и их иконки;
  - `SceneArt` — фон с параллаксом и сменой времени суток;
  - `Glyphs` — иконки UI, монета, огонёк, подарок;
  - `WolfViews` — `MotionClock` (плавный скролл и фаза шага), `WolfView`, `HomeSceneView`, аватар.
  - `ArtGallery` — только DEBUG, запуск с аргументом `-artGallery`.
- `Walk/Features` — экраны: Home, Wardrobe, Pack, Profile, Onboarding.
- `Walk/UI/Components.swift` — общие кнопки, пилюли, карточки.

## Арт-направление
Стиль «милые мультяшные животные ведут себя как люди»: волк ходит на двух лапах, у него есть мимика (брови, глаза, рот), формы — свои кривые, а не только примитивы. Сцена — главный элемент Главной; HUD маленький и не перекрывает волка.

## Команды
```bash
xcodegen generate
xcodebuild test -project Walk.xcodeproj -scheme Walk -destination 'platform=iOS Simulator,name=iPhone 17'
```
Перед завершением задачи сборка и тесты должны проходить.

## Инварианты
- Клиент **никогда** не считает баланс сам: показывает `me.balance` с сервера. Монеты выдаёт только сервер.
- Шаги — только через `StepsProvider`; HealthKit читается `HKStatisticsCollectionQueryDescriptor` с `.cumulativeSum`, ручные записи (`HKMetadataKeyWasUserEntered`) отбрасываются.
- Синк шлёт последние 7 дней; сервер делает upsert и хранит максимум, поэтому шаги за день на экране не уменьшаются.
- Пороги состояний волка — из `config.wolfThresholds` (сервер), `AppConfig.fallback` — только запасной вариант.
- День — локальная дата пользователя (`DayKey`), часовой пояс отправляется на сервер.
- Health-данные не уходят в аналитику/рекламу и не хранятся в iCloud.
- Изменили API — обновите `docs/api.md` здесь и в бэкенде.
