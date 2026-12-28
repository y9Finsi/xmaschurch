# Xmaschurch · релизный шлюз визуального прохода · 24.12.2026

Снимок снят до завершения прохода по кладбищу и повторён сразу после сборки: состав 29 путей не изменился. Godot 4.8, исходный рабочий проект. Проверка не меняет Git-индекс и не подтверждает доступность файлов в удалённом репозитории.

## Воспоминания и топор

- Топор: одна компактная карта шероховатости/металличности 512² в исходной UV-развёртке, 1 поверхность; атрибуция, значения и исходные SHA в [документе материала](DREAM_1_HATCHET_SOURCE.md).
- День 1: не менялся авторский полуразмер, монтаж до пятого маркера завершился и изолированный кадр освободился.
- День 2: Low/Balanced/High теперь передают только пространственное разрешение и AA в изолированное окно. `Original` и неподдерживаемые рендереры оставляют исходный кадр; временные эффекты, камера и сюжет не изменились.
- 36/36 проверок двух реальных сцен в headless с Runtime MCP. Сравнительные кадры Metal не получены: штатная проверка macOS остановила скрытый запуск до запуска Godot. Сообщение `RendererDummy` об одном шейдере при выходе наблюдается отдельно у обоих воспоминаний; проверка материала без этих сцен чистая. Это не замер GPU и не доказательство утечки GPU.

## Граф русской игры и Git

18 игровых точек входа и autoload, 721 транзитивный путь: 692 уже в индексе, 29 существовали только локально. Нулевые отсутствующие ресурсы, коллизии регистра и пересечения с исключениями пресета в **активном графе этого снимка**. Список ниже не включает отдельно требуемые `.import`/`.uid`, `export_presets.cfg` и зависимости, которые GDScript подгружает вызовами `load`/`preload`, но `ResourceLoader.get_dependencies` не включил в граф (например, `scenes/cemetery/post_finish.tres`, его `.gdshader` и `.uid` — все три сейчас локальные, материал присутствует в пакете). Всего 223 untracked в игровом подкаталоге на повторной проверке.

### 29 активных ресурсов вне индекса (снимок)

- `assets/characters/angel/rig/provided/angel_provided.rig.tres`
- `assets/materials/close_finishes/woodshed_slate.tres`
- `assets/materials/grounds/yard_tracked_snow.tres`
- `assets/materials/temple_structure/parish_metric_stone.gdshader`
- `assets/models/hero/Superhero_Male_FirstPerson.gltf`
- `assets/textures/parish_detail_2026/limewashed_brick_color.jpg`
- `assets/textures/parish_detail_2026/limewashed_brick_normal.png`
- `assets/textures/parish_detail_2026/limewashed_brick_orm.png`
- `assets/textures/parish_detail_2026/monastery_flags_color.jpg`
- `assets/textures/parish_detail_2026/monastery_flags_normal.png`
- `assets/textures/parish_detail_2026/monastery_flags_orm.png`
- `assets/textures/winter_pbr_2026/asphalt_snow_ao.png`
- `assets/textures/winter_pbr_2026/asphalt_snow_color_roughness.png`
- `assets/textures/winter_pbr_2026/asphalt_snow_normal.png`
- `assets/ui/branding/xmaschurch_app.ico`
- `assets/ui/branding/xmaschurch_app.png`
- `assets/world_rework_art/dream_1/hatchet_rough_metal.png`
- `scenes/characters/first_person_motion_platforming.tres`
- `scenes/characters/first_person_motion_profile.gd`
- `scenes/environment/local_traces/local_traces.gd`
- `scenes/environment/main_startup_warmup.tscn`
- `scenes/events/day_01/day1_world_chunk.tscn`
- `scenes/events/day_04/family.gd`
- `scenes/events/day_04/forest_return.gd`
- `scenes/ui/main_menu/main_menu.gd`
- `scenes/ui/main_menu/main_menu.tscn`
- `scenes/yard/sauna_world_chunk.tscn`
- `scripts/main_world_stream.gd`
- `scripts/world_camera_look.gd`

## Loafbrr, регистр и Windows

- Бинарные ресурсы старого набора хранят резервные `res://Assets/…` ссылки: по 3 в `Door_B.material` и `Door_C.material`, 11 в импортированной сцене большого GLB, 379 в его демонстрационной сцене. При свежей загрузке `CACHE_MODE_IGNORE_DEEP` ресурсов проекта все шесть карт этих двух дверей разрешились по UID в канонический `res://assets/…`; обе сцены пакета и реальный храм загрузились, храм инстанцировался. Загрузка из нового PCK проверяется отдельно: файловая система Mac может маскировать ошибки отдельного ресурса.
- `assets/LoafbrrAssets/GothicLikeStructures/gltf/GothicLikeStructures.glb`: 194 945 080 байт, SHA-256 `e0a6cfd7ac660c2398c09c47918ed737aa8cdc8e80d8d6cb0f46b0ad16a92822` совпадает с LFS pointer локального HEAD; точного пути нет в локальном снимке `origin/main`. Это не проверка наличия LFS-блока на GitHub.
- Windows x86-64, D3D12, `.exe` + отдельный `.pck`. Проверенный локальный Windows-шаблон Godot 4.8 имеет формат PE32+ и совпадает с ранее сохранённой контрольной суммой официального архива. Экспорт и запуск Windows — разные проверки. Публикация ассетов и бинарников не проводилась.

### Новый локальный экспорт

- 24.12.2026, 01:18 МСК: штатный Windows Desktop export `exit 0`, `Xmaschurch.exe` 104 462 848 Б (PE32+ x86-64) и `Xmaschurch.pck` 731 838 384 Б. Свободно 11 ГиБ после работы. Бинарники не публиковались.
- PCK подключён как единственный основной проект в пустой рабочей папке. 36/36 проверок нового арта: активные храм, кладбище, топор; шесть новых карт храма, тропа и материал фонарей; загрузка старых сцен Loafbrr и все три карты каждой из дверей A–D. Верхнерегистровые пути карточек B/C в самом PCK отсутствуют, карты разрешились по каноническим путям без предупреждений в запуске пакета. 19 старых предупреждений регистра остались на стадии экспорта.
- Отдельная проверка состава пакета: все 11 контрольных игровых сцен и 4 динамические зависимости загружаются, отладочный каталог и 7 карточек в комплекте, проверяемые инструменты, документация и файлы локальной конфигурации исключены. Стартовая сцена → меню → кнопка «Начать» → главный мир прошли в отдельном headless запуске того же PCK. Все три процесса завершились с кодом 0. Присутствуют предупреждения об освобождении объектов при выходе; Windows EXE нативно не запускался, Metal-кадры в этом проходе не сняты.

| Файл | SHA-256 |
| --- | --- |
| `Xmaschurch.exe` | `ba0eed034a0edfb61898c3e59a25e4dd3b835f3c14f1b2edeb2bc861fed6e0d6` |
| `Xmaschurch.pck` | `577b7f75b9afd3f7771d143421953c76bc77726d6dcea0d888a219dd9e89b24e` |
