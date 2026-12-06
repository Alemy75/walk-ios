# Walk — iOS

Клиент Walk: волк живёт вашими шагами из Apple Health.

## Запуск в симуляторе
1. Поднимите бэкенд (репозиторий `walk-backend`): `pnpm install && pnpm dev`. Сервер слушает `http://localhost:8080`.
2. Сгенерируйте проект и откройте его:
   ```bash
   brew install xcodegen
   ```
   ```bash
   xcodegen generate && open Walk.xcodeproj
   ```
3. Запустите схему `Walk` на любом iPhone-симуляторе.

В симуляторе нет шагов, поэтому в Профиле → «Для разработчика» включите **Тестовые шаги** и выставьте число ползунком.
Сервер хранит максимум шагов за день, так что уменьшить шаги в течение дня нельзя — для проверки грустного волка используйте новый аккаунт или галерею арта.

## Запуск на своём iPhone (без платного аккаунта)
1. Xcode → Settings → Accounts → добавьте свой Apple ID (Personal Team).
2. В таргете `Walk` → Signing выберите Personal Team; при конфликте поменяйте `PRODUCT_BUNDLE_IDENTIFIER` в `project.yml` на уникальный и перегенерируйте проект.
3. Телефон и Mac — в одной Wi-Fi сети. В Профиле → «Адрес сервера» введите `http://<имя-мака>.local:8080` и нажмите Return.
4. Подпись Personal Team действует 7 дней — потом просто запустите из Xcode снова.

Sign in with Apple требует платного аккаунта, поэтому в MVP вход по устройству (`WalkAppleSignInEnabled = false` в Info.plist, `ALLOW_DEVICE_AUTH=true` на сервере).

## Галерея арта
Запуск с аргументом `-artGallery` (Scheme → Run → Arguments) показывает все позы волка и предметы. Работает только в DEBUG.

## Тесты
```bash
xcodebuild test -project Walk.xcodeproj -scheme Walk -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Замена графики
Вся графика — векторные заглушки в `Walk/Art`. Чтобы перейти на картинки или покадровую анимацию, замените отрисовку в `WolfArt`, `ItemArt`, `SceneArt` и `Glyphs`. Экраны используют только `WolfView`, `HomeSceneView`, `WolfAvatarView`, `ItemIconView` и `GlyphView`, поэтому менять их не придётся.
