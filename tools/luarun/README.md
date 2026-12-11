# luarun — запуск тестов без Docker

Запускает Lua-файлы и спеки `spec/System/*_spec.lua` на LuaJIT самого PoB (`runtime/lua51.dll`).
Обычный Lua не подходит: код PoE2 использует `+=`, который понимает только пропатченный LuaJIT из PoB.
Ничего ставить не нужно, кроме .NET SDK.

```bash
# одна спека (путь относительно src/, как у busted)
dotnet build tools/luarun -c Release -o tools/luarun/bin/out
tools/luarun/bin/out/luarun.exe ../spec/System/TestGemSelectControl_spec.lua < /dev/null

# все спеки, итог по файлам; полный вывод — в tools/luarun/bin/results/
tools/luarun/run-all.sh
```

Как устроено:

- `Program.cs` — загружает `runtime/lua51.dll`, делает рабочей папкой `src/`, запускает `run-spec.lua`;
- `run-spec.lua` — задаёт `package.path/cpath` на `runtime/`, загружает `HeadlessWrapper.lua` (как helper в `.busted`), затем `busted-lite.lua` и спеку;
- `busted-lite.lua` — минимальная замена busted: `describe`, `it`, `before_each`, `after_each`, `teardown`, `pending`, `finally`, `spy.on` (+ `assert.spy(...).was_called/was_not_called`) и формы `assert.*`, которые встречаются в спеках. Неизвестная форма — ошибка «unsupported assert», её надо дописать.

Отличия от busted: все тесты одного файла выполняются в одном состоянии Lua (как и у busted с helper), каждый файл — отдельным процессом, поэтому подмены из других спек сюда не доходят (в Docker доходят); теги (`#builds`) не поддерживаются. Как в busted: каждый файл спек работает в своём окружении (присваивание глобальной переменной в спеке не меняет функции PoB), assert без аргументов (кроме `is_nil`) — ошибка.

`< /dev/null` нужен на случай ошибки при запуске PoB: `HeadlessWrapper` тогда ждёт Enter (`run-spec.lua` в этом случае сам завершается с ошибкой).

## Отчёт о покрытии перевода

```bash
tools/luarun/ru-report.sh   # итог в консоль, полный список — tools/luarun/bin/ru-report.txt
```

`ru-report.lua` вызывает `Modules/LangReport.lua`. Отчёт считает долю русских текстов у баз, уникальных предметов (названия и строки модов выбранного варианта), аффиксов (названия и строки) и камней. Ниже итогов он перечисляет всё, что осталось на английском, начиная с самых частых строк.

## Проверка перевода, как в CI

```bash
tools/luarun/ru-check.sh                        # то же, что задание ru_translation в CI
RU_UPDATE_BASELINE=1 tools/luarun/ru-check.sh   # пересоздать tools/ci/ru-baseline.txt
tools/luarun/ru-layout.sh                       # раскладка: сильно сжатые и не влезающие русские подписи
```

Подробности — в начале `tools/ci/ru-translation.lua`.
