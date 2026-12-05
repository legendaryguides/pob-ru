# Загрузчик данных игры

`extract.mjs` заменяет `bun_extract_file.exe`. Он скачивает нужные файлы PoE2 с CDN обновлений GGG (`patch-poe2.poecdn.com`), поэтому ни игра, ни `Content.ggpk` не нужны. Использует npm-пакет [pathofexile-dat](https://www.npmjs.com/package/pathofexile-dat).

## Установка

```
cd tools/gamedata
npm install
```

## Экспорт в PoB

В Dat View (`src/Export/Launch.lua`) в поле «Source from GGPK/Steam PoE path» указать:

- `cdn` — последний патч (версия запрашивается у `patch.pathofexile2.com:13060`);
- `cdn:0.5.5.7` — конкретный патч. CDN хранит только текущий патч: после выхода нового старая версия отдаёт 404, поэтому обычно нужен просто `cdn`.

Дальше экспорт работает как обычно: файлы раскладываются в `src/Export/ggpk/`.

## Вручную

```
node extract.mjs version
node extract.mjs list-files cdn > files.txt
node extract.mjs extract-files cdn OUT_DIR Data/Balance/Russian/BaseItemTypes.datc64
node extract.mjs extract-files --regex cdn OUT_DIR "^data/statdescriptions/\w+\.csd$"
```

Бандлы кэшируются в `.cache/<версия>`; при смене патча старый кэш удаляется.

## Сколько придётся скачать

```
node extract.mjs bundles cdn:0.5.5.10 Data/Balance/Russian/PassiveSkills.datc64 ...
```

Команда печатает для каждого файла его бандл и пометку: `cached` (бандл уже в кэше) или `download N MB` (размер по HEAD-запросу), а в конце — сколько всего придётся скачать. Сами файлы она не скачивает.
