# Sprite Rig 2.5D

В Godot панель называется **Дни и персонажи**. Для расстановки предметов по дням доступен и [инспектор главной сцены](../../docs/WORLD_MAP.md).

Плагин для 2.5D-персонажей из слоёв: дыхание, моргание, параллакс, карты нормалей,
использование в 2D (UI/CanvasLayer) и в 3D-мире (билборд со светом сцены).

## Что внутри

| Файл | Назначение |
| :--- | :--- |
| `rig/sprite_rig_def.gd` | `SpriteRigDef` — ресурс-описание персонажа: холст, стопы, слои (пивоты, родители, z, parallax, depth, текстуры, нормали), референс, композитная нормаль. |
| `rig/sprite_rig_layer.gd` | `SpriteRigLayer` — один слой-кость. |
| `rig/sprite_rig.gd` | `SpriteRig` (Node2D) — собирает кости/спрайты в рантайме, анимирует. Для 2D/UI/стенда. |
| `rig/sprite_rig_3d.gd` | `SpriteRig3D` (Node3D) — риг в 3D-мире: SubViewport → квад-билборд, PBR-материал с normal map, параллакс от камеры. |
| `preview/sprite_rig_bench.tscn/.gd` | Универсальный тест-стенд (аналог `index.html`): пресеты, слайдеры, оверлей костей, референс. |
| `rig/character_sprite.gd` | `CharacterSprite` (Sprite3D, `@tool`) — мировой персонаж-спрайт: текстуры/эмоции, позы, рост в метрах, наклон, анимация (дыхание/дрожь/парение), маршрут по Path3D. |
| `rig/character_def.gd` | `CharacterDef` — карточка персонажа-спрайта (PNG, эмоции, позы, анимация, рост) для дока. |
| `rig/character_stage.gd` | `CharacterStage` (Node3D, `@tool`) — группа персонажей/объектов на сцене, видимая в игре только в свой день / фазу / этап Дня 0 / при выполненном условии. |
| `rig/stage_kit.gd` | `StageKit` — единая логика состояния сцены: снимок `{day, phase, day0_stage, tasks, repairs}`, разбор условий (`task:`, `repair:`, `day>=`, `day0<=`, `phase==`, `!`), поиск групп, применение снимка. |
| `rig/stage_director.gd` | `StageDirector` (Node, `@tool`) — хранит превью состояния сцены в редакторе (день/фаза/этап Дня 0/задачи) и применяет его к `CharacterStage`; в игре не работает. |
| `rig/confession_seat.gd` | `ConfessionSeat` (Marker3D, `@tool`) — слот прихожанина на скамье: `occupant` = id карточки исповеди, в редакторе сразу показывает его полупрозрачный силуэт. |
| `rig/scene_isolation.gd` | Изоляция локаций в редакторе: на корне сцены (`Мир`) прячет в 3D-вьюпорте баню, жилое крыло, финал Ночи 3 и др. (`hide_in_editor`), в игре не влияет; перед сохранением видимость возвращается. |
| `ui/sprite_rig_dock.gd` | Док редактора «Sprite Rig 2.5D»: вкладки «Персонажи» (поиск, фильтр категорий, детали, кисть постановки, undo/redo), «Дни» (превью сцены), «Риги». |
| `plugin.gd` | Точка входа `EditorPlugin`: создаёт док и пробрасывает клики 3D-вьюпорта в кисть постановки. |

## Папки персонажей

```
assets/characters/
  demon_girl/            # 2.5D-риг: слои, normals/, reference.png, demon_girl.rig.tres
  angel/                 # angel.png, silhouette.png, expressions/, effects/angel_glow.gdshader, angel.character.tres
  demon/                 # base.png, expressions/, effects/, demon.character.tres
  parishioners/<id>/     # base.png, expressions/, <id>.character.tres
    day0_silhouette, day1_01_oldwoman, day1_02_man, day1_03_boy,
    day1_04_woman, day1_05_knows, day1_06_silent
```

- Эмоции: PNG кладутся в `<персонаж>/expressions/` (например `sad.png`), затем ключ → текстура
  добавляется в `expressions` карточки (`CharacterDef` или `ConfessionData`) и выбирается в инспекторе.
- Эффекты (шейдеры/материалы) — в `<персонаж>/effects/`.

## Персонажи-спрайты в сцене (CharacterSprite)

`@tool`-скрипт висит на всех спрайтах персонажей в сценах (`main`, `night3_finale`,
`dream_1..3`, `catholic_church`, `sauna`). В редакторе:
- позиция/поворот/масштаб — обычным гизмо; `height` > 0 подгоняет спрайт под рост в метрах (стопы в origin);
- `emotion` / `expressions` / `poses` / `pose` / `animation` / `lean_deg` / `pitch_deg` — в инспекторе;
- `face_camera = true` — ручной поворот к камере с наклоном (нативный billboard Fixed Y наклон игнорирует);
- маршрут: `route_path` → Path3D, `route_mode` = off / loop / pingpong / once, `route_speed`.
  Точки кривой Path3D правятся в 3D-вьюпорте (тяни точки, клик по кривой добавляет точку).

В доке (вкладка «Персонажи»):
- сверху поиск (имя / id / категория) и фильтр по категории, ниже компактный список карточек;
- выбрал карточку → панель деталей: превью, эмоция, поза, анимация, рост, видимая часть;
- «Кисть: поставить» — включи и кликай по полу в 3D-вьюпорте: персонаж встанет в точку клика
  (кисть остаётся активной, пока не выключишь её повторным кликом по кнопке);
- «Кисть: на скамью» (у кого есть карточка исповеди) — клик по маркеру `ConfessionSeat` сажает
  прихожанина на этот слот (`occupant`);
- «＋ В сцену» / «＋ С маршрутом» — поставить перед камерой редактора (с Path3D-маршрутом);
- если в сцене выделен `CharacterStage` (или нода внутри неё) — новые персонажи ложатся внутрь группы;
- если в сцене выделен `CharacterSprite` — под списком появляются его свойства (эмоция, поза,
  анимация, рост, видимая часть) и кнопка «＋ Маршрут к выбранному»; правки применяются сразу;
- если выделен `ConfessionSeat` — показываются настройки слота (прихожанин, видимая часть, подъём, шаг вперёд);
- все изменения сцены идут через undo/redo (Ctrl+Z / Ctrl+Shift+Z).

### Постановка сцен: состояние, группы, слоты

Никаких координат и «кто где стоит» в коде — всё живёт в сцене:

- **`StageDirector`** (на узле `Дни` сцены `main.tscn`) хранит превью состояния сцены:
  день 0..3, фаза (любая/день/вечер/ночь), этап Дня 0 (-1..6), «все задачи дня выполнены»,
  «все починки дня выполнены». Вкладка дока «Дни» крутит эти поля (с undo), сцена сразу
  показывает, что будет видно в игре. Перед сохранением сцены превью снимается, чтобы в `.tscn`
  не попали чужие `visible = false`. В игре `StageDirector` не работает — там читается `GameState`.
- **`CharacterStage`** (Node3D) — группа: положи внутрь персонажей/ноды и задай условия:
  `day` (-1 любой), `phase` (-1 любая / 0 день / 1 вечер / 2 ночь), `day0_stage_min..day0_stage_max`,
  `condition` (`""` всегда, `task:<id>`, `repair:<id>`, `day>=2`, `day0>=5`, `phase==2`,
  голый ключ задачи/починки, `!` — отрицание), `hide_when_inactive`.
  В игре видимость пересчитывается по `GameState` (сигнал `state_changed`), в редакторе — по
  превью `StageDirector`; без превью группа видна всегда. Вкладка «Дни» показывает список
  групп с условием и текущим состоянием («видна»/«скрыта»), клик по строке выделяет группу.
- **`ConfessionSeat`** — слот прихожанина на скамье (`Храм/Мебель/Скамьи/Левая 1/Место 1` в `main`).
  `occupant` — id карточки из `data/confessions` (например `day1_02_man`), пусто — место
  заполняется автоматически следующими по очереди. В обычном режиме редактора слоты пустые;
  полупрозрачные силуэты прихожан видны только в превью состояния (StageDirector, день = день
  карточки). `visible_part` — какая часть видна над скамьёй, `raise_y` — подъём спрайта над
  маркером, `stand_forward` — на сколько шагов выйти вперёд перед подъёмом.
  `confessional.gd` только читает слоты из сцены — формулы рассадки в коде больше нет.
- **`Дни/День 0/Вступление/Parishioner`** (`scenes/events/day_00/parishioner.gd`, `@tool`) — силуэт прихожанина Дня 0: в
  редакторе скрыт, показывается только в превью состояния «День 0 → Прихожанин ждёт» (этап 5)
  у алтаря. Любой узел сцены может добавить метод `on_stage_preview(snap, active)` — StageKit
  вызовет его при каждом изменении превью (так работают слоты и силуэт).
- **Изоляция локаций**: `hide_in_editor` на корне `Мир` скрывает в редакторе только
  баню, жилое крыло, кухню, финал Ночи 3, соседнюю избу, двор; орган (`OrganStation`) виден.
  Снять/включить изоляцию — галка `editor_isolate` у корня или кнопка в доке.
- **Огоньки Дня 0** — маркеры `Day0/Flames/Side` (14 шт.) и `Day0/Flames/Columns` (2 шт.);
  `day0_sequence.gd` строит огоньки по их мировым позициям. Двигай/добавляй маркеры гизмо.
- Точки исповеди (`ConfessionPoints/*`) — `ConfessionData.entry_point/stop_point/exit_point`
  теперь просто имена маркеров (`Entry`, `Waiting`, `Close`, `Stop`, `Exit`, `Stairs`, ...);
  их можно менять в Confession Studio или в инспекторе карточки.

### Эмоции в исповеди

- В `ConfessionData`: `animation`, `animation_speed`, `animation_amount`, `face_camera`, `lean_deg`, `pitch_deg`;
  у реплик/ответов/вердиктов — необязательное поле `emotion` (ключ из `expressions`).
- `ConfessionExporter` пишет в `.dialogue` команды `do set_emotion("ключ")` перед нужной репликой.
- `confessional.gd` вызывает `set_emotion(key)` → `CharacterSprite.set_emotion` (day0 — тоже).
- В Confession Studio: раздел «Эмоции» и выбор эмоции у реплик и вердиктов.

## Как добавить нового персонажа

1. PNG-слои в едином холсте (например 1344×2985, RGBA) в `assets/characters/<id>/`.
2. (опц.) карты нормалей:
   `python3 tools/gen_normal_maps.py assets/characters/<id>` → `normals/<layer>_n.png` + `normals/composite_n.png`.
3. Создать `assets/characters/<id>/<id>.rig.tres` (Resource типа `SpriteRigDef`) со слоями.
   Ключи для анимации: `legs`, `torso`, `arm_left`, `arm_right`, `head`, `eyes`, `brows`, `nose`, `mouth`, `hair`
   (отсутствующие просто пропускаются; нестандартные ключи двигаются только параллаксом).
4. В доке плагина нажать «Стенд» (потыкать) или «+ 3D» / «+ 2D» (добавить в открытую сцену).

## Использование

### 2D / UI
`scenes/characters/demon_girl.tscn` (Node2D + `SpriteRig`) — инстанс в CanvasLayer/сцену.
Параметры: `breath_speed`, `breath_depth`, `sway_amount`, `volume_3d`, `depth_scale`, `mode_3d`,
`canvas_tilt`, `ground_shadow`, `use_normal_maps`, `playing`. Позиция: `set_rig_transform(pos, scale)`.
Взгляд: `pointer_active = true; pointer_look = Vector2(-1..1, -1..1)`.
Со слоями-нормалями работает 2D-свет (`Light2D`).

### Размер персонажа в сцене
- `SpriteRig` (2D): `rig_scale` (0.05..4.0) — множитель размера костей; плюс обычные scale/position/rotation узла (гизмо в редакторе работают как обычно, скрипт их не перетирает).
- `SpriteRig3D` (3D): `world_height` (метры, 0.2..6.0) + `width_scale` — квад и позиция стоп пересчитываются на лету, в рантайме и в инспекторе; `set_world_height(h)` — алиас.
- Оба скрипта `@tool`: в редакторе видно превью (дыхание/моргание) и сразу видно изменение размера.
- В тест-стенде есть слайдер «Character Scale».

### 3D-мир
`scenes/characters/demon_girl_3d.tscn` (Node3D + `SpriteRig3D`) — origin = стопы.
- `world_height` — высота в метрах; `billboard_mode` — Fixed Y / Full / Off.
- `lit`, `normal_strength`, `self_illumination` (чтобы не проваливался в чёрное в тёмных сценах).
- Depth: `parallax_depth` (множитель параллакса слоёв), `camera_parallax` + `parallax_distance`
  (взгляд/сдвиг слоёв от положения камеры), `render_scale` (разрешение SubViewport), `render_priority`.
- Взгляд вручную: `set_look(Vector2)` / `clear_look()`.
- Анимация: `breath_speed`, `breath_depth`, `sway_amount`, `playing`.

### Изоляция локаций в редакторе

`main.tscn` — одна большая локация: храм + жилое крыло (`LivingWing`), баня (`Sauna`, z=-50),
финал Ночи 3, кухня, орган, двор, соседняя изба. Чтобы они не мешали редактировать храм:
- на корне `Мир` висит `scene_isolation.gd`; `hide_in_editor` — список скрываемых в редакторе
  групп (по умолчанию Sauna, LivingWing, KitchenRoutine, OrganStation, Night3Finale, NeighborIzba,
  SaunaEnterPortal, AxeAndStump, IzbaPorchLight, YardFence, YardCleanup);
- в инспекторе корня галка `editor_isolate` или кнопка дока «Локации: скрыть / показать (редактор)»;
- скрытие только для редактора: в игре и в сохранённом `.tscn` видимость не меняется;
- мебель храма и жилого крыла расставляйте в `main.tscn`. Баня и финал открываются отдельно в `sauna.tscn` и `night3_finale.tscn`.

### Тест-стенд
`scenes/characters/demon_girl_preview.tscn` — F6. Или док плагина → «Стенд» (назначает `rig_def` на `sprite_rig_bench.tscn`).

### Debug-меню игры
- F1 → чекбокс «Demon Girl (3D)» — спавнит/убирает персонажа перед камерой в текущей сцене.
- Кнопка «▶» у локации/закладки или «▶ Запуск отсюда» — мгновенный перезапуск игры в этой точке
  (`user://debug_quickstart.json` + флаг `--quickstart`, одноразово).
