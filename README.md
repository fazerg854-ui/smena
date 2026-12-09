# СтройСмена — пилот

Веб-приложение (Flutter), устанавливается на экран телефона как PWA.
Три модуля: отметка смены с фото и геозоной, склад, отчёты по объекту.

## Что нужно от вас

1. **Supabase** (бесплатный тариф): создайте проект, выпишите `Project URL` и `anon public key`.
2. **Telegram-бот**: позже, для сводок по сменам.
3. На Windows включён **Smart App Control** — он блокирует компилятор шрифтов Flutter
   (`impellerc.exe`). Сборка идёт только на другой машине/среде или после отключения SAC
   (необратимо). Подробности — в конце.

## Запуск

1. В SQL Editor Supabase выполните `supabase/schema.sql`.
2. Включите вход по e-mail в Authentication → Providers.
3. Задайте URL и ключ проекта:
   ```
   cd app
   flutter run -d chrome --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
   ```
   Либо отредактируйте `app/lib/src/config.dart`.
4. Роли: после регистрации ИТР/руководителя в таблице `profiles` поменяйте `role`
   на `engineer` или `manager`.

## Структура

- `supabase/schema.sql` — таблицы, RLS, триггеры (геозона, фото).
- `app/lib/src/screens/shifts/` — смена: проверка геозоны → фото → запись.
- `app/lib/src/screens/attendance/` — «Кто на объекте» для ИТР/руководителя (день/ночь + Excel).
- `app/lib/src/screens/stock/` — материалы и инструменты, приход/расход, «где лежит».
- `app/lib/src/screens/reports/` — отчёты по объекту.
- `app/lib/src/screens/sites/` — создание объектов: «взять мою локацию», радиус.

## Известные ограничения

- SAC на этой машине блокирует `impellerc.exe` → `flutter build web`, `flutter run -d web-server`
  и `flutter run -d chrome` падают на этапе компиляции шейдеров. Код при этом чистый
  (`flutter analyze` — 0 ошибок, остались только предупреждения об устаревших API).
  Обход: в PowerShell с правами администратора ослабить защиту и добавить папку SDK как доверенную:
  ```powershell
  Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' VerifiedAndReputablePolicyState 0
  # перезагрузка; затем
  Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' VerifiedAndReputablePolicyState 2
  ```
  Либо собирать в GitHub Codespaces / на другой машине без SAC.
- Android SDK не установлен (`flutter doctor`); для APK нужен Android Studio.
