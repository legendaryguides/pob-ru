# SimpleGraphic (RU)

Патч к [PathOfBuilding-SimpleGraphic](https://github.com/PathOfBuildingCommunity/PathOfBuilding-SimpleGraphic) для поддержки русского языка. Сам движок в репозиторий не копируется: GitHub Actions ([build-simplegraphic.yml](../.github/workflows/build-simplegraphic.yml)) скачивает исходники нужной версии, накладывает патч и собирает DLL.

## Что внутри

- `ru-unicode.patch` — изменения движка:
  - `engine/render/r_font.cpp`: глифы для любых символов Unicode, а не только для 128 ASCII. Поддерживаются оба формата `.tgf`: старый `GLYPH x y w sl sr;` (символ определяется порядком строк) и BMFont-строки `char id=… x=… y=… width=… height=… xoffset=… yoffset=… xadvance=…`.
  - `ui_main.cpp`: событие `OnChar` передаёт в Lua символы с кодом от 128 строкой UTF-8, а не именем клавиши. Иначе русские буквы нельзя ввести с клавиатуры.
- `fonts/` — шрифты с кириллицей в формате BMFont. В сборке они кладутся в `runtime/SimpleGraphic/Fonts`.

## Сборка

Запустите workflow «Build SimpleGraphic (RU)» во вкладке Actions. Он также запускается сам при push в `SimpleGraphic/**`. Первая сборка долгая, потому что vcpkg собирает зависимости; дальше их берёт кэш.

Артефакт `runtime-ru` распаковывается поверх `runtime/`. Внутри все DLL (движок, LuaJIT, fmt, ANGLE и т.д. из одной сборки) и папка `SimpleGraphic/Fonts`.

## Обновление на новую версию SimpleGraphic

1. В workflow поменять `SG_REF` на новый коммит основного репозитория.
2. Проверить, что патч накладывается: `git apply --check ru-unicode.patch` в чистом клоне нужной версии.
3. Если не накладывается — применить изменения вручную и пересоздать патч через `git diff > ru-unicode.patch`.
