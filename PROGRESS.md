# xmaschurch — Прогресс разработки

Дизайн-документ: [DESIGN.md](./DESIGN.md)
Движок: Godot 4.8-stable (arm64, macOS, Forward+, Jolt Physics)
Проект Godot: `xmaschurch/project.godot`

---

## Этапы

- [x] **Этап 1 — Сетап Godot и скелет проекта**
- [x] **Этап 2 — База и вайб** (FPS-контроллер, RayCast-интерактив, прицел, VHS-шейдер, грейбокс-коробка храма и двора, дверь)
- [x] **Этап 3 — Ядро систем** (`GameState` с `DAY_TASKS`, `TaskObject` для рутин через Инспектор, динамические подсказки, HUD, кровать с затемнением, смена освещения/тумана День/Вечер/Ночь)
- [ ] **Этап 4 — Механика исповедей** (кабинка с решёткой, 2D-силуэт, система диалогов с уточняющими вопросами и 3 вердиктами, флаги последствий)
- [ ] **Этап 5 — Локации и дневные рутины** (двор/уборка снега и веток, кухня/готовка, забор День 1, орган День 2 с мини-игрой, крыша и крест День 3, душевая)
- [ ] **Этап 6 — Сюжет: 3 дня, 3 ночи, 3 сна и концовки** (День 0, Сон 1 бэкстори, Сон 2, душ «Психо» + Демон №1, Сон 3 + Демон №2, Ночь 3 финал, 3 концовки)
- [ ] **Этап 7 — 2D-в-3D арт, звук и полиш** (спрайты прихожан/Ангела/Демона, PS1-текстуры, эмбиент ветра/скрипов, audio stings, тест и билд)

---

## Этап 1 — Сетап Godot и скелет проекта (готово)

Дата: 2026-12-14

### Что сделано
- Проверена установка `Godot_v4.8-stable` (arm64) в `/Applications/Godot.app`.
- Проект создан в `xmaschurch/xmaschurch/` (рендерер `Forward+`, физика `Jolt Physics`, фильтр текстур `Nearest` для чётких ретро-спрайтов).
- Настроен `xmaschurch/project.godot`:
  - окно `1280×720` (`viewport_width=1280`, `viewport_height=720`);
  - Input Map: `move_forward` (W), `move_back` (S), `move_left` (A), `move_right` (D), `interact` (E / ЛКМ), `pause` (Esc).
- Создана структура папок внутри `res://`:
  - `scenes/` (`church/`, `confessional/`, `shower/`, `dreams/`, `ui/`)
  - `scripts/`
  - `shaders/`
  - `assets/` (`sprites/`, `textures/`, `models/`, `audio/`)
  - `data/`
- Проверен импорт и парсинг конфига через `Godot --headless --editor --quit` — ошибок нет.

### Известные нюансы
- Проект вложен в `xmaschurch/xmaschurch/` (в корне репо лежат `DESIGN.md` и `PROGRESS.md`).
- Создана стартовая сцена `scenes/church/church_graybox.tscn` (пол, задняя стена, тёплый свет, туман) и назначена `Main Scene`.

---

## Этап 2 — База и вайб (готово)

### Что сделано
- Собрана сцена игрока `scenes/player.tscn` (`CharacterBody3D` + `CollisionShape3D` + `Camera3D` на `y = 1.6`).
- Написан скрипт `scenes/player.gd` (ходьба на WASD, обзор мышкой, прыжок на Пробел, гравитация, переключение захвата курсора на `Esc`).
- Базовый RayCast-интерактив (`RayCast3D`, `PromptLabel`, точка-прицел `Crosshair` в `player.tscn`, проверка `interact()` в `player.gd`).
- VHS/PS1 пост-процесс шейдер (`shaders/vhs.gdshader` + `VHSOverlay` в `player.tscn`).
- Грейбокс храма и двора в `scenes/church/church_graybox.tscn`: проём с дверью (`scripts/door.gd`, открывается на `E`), алтарь, кабинка исповедальни, снежный двор (`YardFloor`) и холодный свет (`YardLight`).


---

## Архитектура рутин и систем (Этап 3)

- **`scripts/game_state.gd` (Autoload `GameState`):**
  - Хранит текущий день (`day: 0..3`), фазу (`День / Вечер / Ночь`) и прогресс задач `current_tasks`.
  - Вверху файла лежит словарь `DAY_TASKS` — список дел для каждого дня (`0..3`). Чтобы добавить или переименовать задачу, достаточно поправить одну строчку в `DAY_TASKS`.
  - Сигнал `state_changed` автоматически обновляет HUD игрока и видимость предметов.
- **`scripts/task_object.gd` (`TaskObject` для `CSGBox3D`):**
  - Универсальный скрипт для любой рутины. Настраивается мышкой в Инспекторе без правки кода:
    - `task_id` — ключ задачи из `DAY_TASKS`
    - `prompt_text` — текст подсказки при наведении (`[E] ...`)
    - `active_day` — в какой день предмет активен (`-1` = каждый день)
    - `hide_on_interact` — исчезать ли после выполнения
- **`scripts/bed.gd` (`Bed`):**
  - При нажатии `E` вызывает `player.sleep_fade(...)` (плавное затемнение экрана через `FadeRect`), переключает фазу (`advance_phase()`) и обновляет HUD.
- **`scenes/player.gd` + `player.tscn`:**
  - `RayCast3D` проверяет `interact()` и берёт личную подсказку `get_prompt()`, если она есть у объекта.
  - `StatusLabel` (левый верхний угол) показывает текущий день, фазу и чек-лист `[ ]` / `[x]`.
- **`scripts/day_night_lighting.gd` (`WorldEnvironment`):**
  - Слушает `GameState.state_changed` и меняет фон неба, плотность/цвет тумана и `YardLight` под фазы `День / Вечер / Ночь`.


---

## Окружение и атмосфера (дополнение к Этапу 3)

- **Свечи (`scenes/church/candle.tscn`, `scenes/church/candle_flicker.gd`):**
  - Переиспользуемая сцена свечи (`CSGCylinder3D` + огонёк с `emission` + `OmniLight3D`).
  - Скрипт мерцания с `@export`-параметрами (`base_energy`, `flicker_amount`, `flicker_speed`).
- **Снегопад во дворе (`scenes/church/snow_particles.tscn`, `scenes/church/snow_weather.gd`):**
  - Оптимизированный `GPUParticles3D` (`amount = 260`, `fixed_fps = 30`, `Billboard` `QuadMesh`).
  - Привязан к `GameState.state_changed`: меняет `amount_ratio` и `speed_scale` для фаз `День / Вечер / Ночь`.
- **Базовые материалы (`assets/materials/*.tres`):**
  - `wood_floor.tres`, `wood_furniture.tres`, `church_wall.tres`, `snow.tres` (`StandardMaterial3D`) назначены в `church_graybox.tscn`.

- **Phantom Camera + Шкаф-укрытие (`scenes/church/closet.tscn`, `scenes/church/closet.gd`):**
  - Установлен плагин `Phantom Camera` (MIT); на `Player/Camera3D` добавлен `PhantomCameraHost`, на `Player/Head` — `PlayerPhantomCamera` (`priority = 10`).
  - Сделан шкаф со щёлкой между дверцами: по `E` камера перелетает внутрь (`priority = 20`), ходьба игрока (`player.can_move`) блокируется, по повторному `E` игрок выходит обратно.
- **Тест камеры на исповедальне (`scripts/confessional_camera_test.gd`):**
  - Переключатель `PhantomCamera3D` на `Confessional` по `E` (заготовка под сцену исповеди).

---

## Окружение, ассеты, звук и UI (дополнение перед Этапом 4)

- **Гора и горизонт:**
  - Процедурная заснеженная гора (`scenes/church/mountain_terrain.tscn` / `mountain_terrain.gd`, `@tool`, `FastNoiseLite`, ~3200 треугольников, 1 draw call).
  - Кольцо горизонта с лесом (`HorizonRing` в `church_graybox.tscn`, текстура `assets/textures/horizon_forest.png`).
- **Свечи и пропсы:**
  - Добавлен скрипт `scenes/church/candle_stand.gd`.
  - Импортированы паки моделей: `assets/models/derelict_furniture/` (стул, диван, холодильник, матрас, полка, ваза — расставлены в `DerelictFurniture`) и `assets/retroworld/` (камни, стены сарая, башня, растительность).
  - Собраны префабы деревьев в `scenes/props/` (`pine_a.tscn`, `spruce_a.tscn`, `spruce_b.tscn`, `picea_abies_a.tscn`).
- **Звук:**
  - Рабочие файлы в `assets/audio/`: `wind_loop.wav` (подключён к `WindAudio`), `step_snow.wav`, `footstep_wood.ogg`, `door_open.ogg`.
  - В проекте также лежит исходная библиотека `Sound FX Starter Pack Vol. 1/` (не разобрана по папкам).
- **UI и плагины редактора:**
  - Меню паузы: `scenes/ui/pause_menu.tscn` / `pause_menu.gd`.
  - Подключены плагины: `PolyHavenImport`, `godot_mcp_toolkit`, `itch-oauth`, `itch_library_viewer`, `phantom_camera`.