# Place1

Пустой Roblox-проект с разработкой Luau в VS Code через официальный Roblox Script Sync. Rojo в проекте не используется.

## Структура

```text
ServerScriptService/
  Bootstrap.server.luau       # серверная точка входа
ReplicatedStorage/
  Shared/
    SmokeTest.luau            # общий тестовый модуль
StarterPlayerScripts/
  ClientBootstrap.local.luau  # клиентская точка входа (LocalScript)
```

Имена корневых каталогов соответствуют Roblox services. Script Sync синхронизирует только Luau-скрипты и папки; place, модели и остальные объекты продолжают храниться в Studio.

## Первичная настройка Script Sync

1. Откройте `Place1.rbxl` в Roblox Studio.
2. Если Script Sync отсутствует, откройте **File → Beta Features**, включите **Script Sync**, нажмите **Save** и перезапустите Studio.
3. В **Explorer** нажмите правой кнопкой на **ServerScriptService** и выберите **Script Sync → Sync to…**.
4. Укажите корень этого репозитория, а не каталог `ServerScriptService` внутри него.
5. Повторите привязку к тому же корню для **ReplicatedStorage** и **StarterPlayer → StarterPlayerScripts**.
6. При неожиданном конфликте не подтверждайте добавления или удаления, пока список изменений не будет проверен.

После первой привязки Studio запоминает каталоги и обычно возобновляет синхронизацию при следующем открытии place.

## VS Code

Проект рекомендует расширения, но не устанавливает их автоматически:

- [Roblox Luau Language Server](https://marketplace.visualstudio.com/items?itemName=JohnnyMorganz.luau-lsp) — автодополнение, типы и навигация (`JohnnyMorganz.luau-lsp`).
- [StyLua](https://marketplace.visualstudio.com/items?itemName=JohnnyMorganz.stylua) — форматирование (`JohnnyMorganz.stylua`).
- [Selene](https://marketplace.visualstudio.com/items?itemName=Kampfkarren.selene-vscode) — статический анализ (`Kampfkarren.selene-vscode`).

Для понимания DataModel языковым сервером также рекомендуется вручную установить Studio-плагин [Luau Language Server Companion](https://create.roblox.com/store/asset/10913122509/Luau-Language-Server-Companion).

После установки StyLua репозиторий форматирует `.luau`-файлы при сохранении. Откройте корень проекта через **File → Open Folder** в VS Code.

## Рабочий цикл

1. Редактируйте Luau-файлы на диске в соответствующем каталоге service.
2. Дождитесь появления изменений в Explorer Studio.
3. Запустите Playtest и проверьте серверный и клиентский Output.
4. Перед коммитом убедитесь, что в Git попадают код и конфигурация, но не `Place1.rbxl` и его lock-файл.

Бинарный place-файл остаётся локально и не удаляется. Для его резервного копирования используйте публикацию/сохранение в Studio или отдельное хранилище, а не обычные Git-диффы.
