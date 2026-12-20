# Старые ассеты с раскрытым применением ИИ

Это факт происхождения, не вывод по внешнему виду. В новой работе такие
модели, текстуры, аудио или картинки не добавлялись. CC0 даёт право применять
пак, но не делает его результатом ручного моделинга. Статус «в игре» здесь
означает привязку к видимой поверхности в текущем прохождении/срезе сцены,
не обязательно присутствие в кадре.

## Подтверждено генеративное происхождение модели

На страницах Mint отдельно сказано, что скачиваемый GLB создан Mint Modeler по
описанию/референсу; он содержит свои карты. Производные диффузные, рельефные
и ORM-карты наследуют этот источник. Это не относится ко всем ангелам проекта.

| В игре | Производные карты | Источник |
|---|---|---|
| `assets/final_church_assets/stone_garden_angel.glb`: коленопреклонённая фигура в алтарной композиции и неподвижный памятник семейной могилы | `assets/final_church_assets/stone_garden_angel_{diffuse,normal,orm}.png` | [Stone Garden Angel Statue — Mint](https://mint.gg/free-3d-models/stone-garden-angel-statue) |
| `assets/final_church_assets/wooden_wall_cross.glb`: алтарная фигура и три креста храма, в том числе сюжетный участок крыши | `assets/final_church_assets/wooden_wall_cross_{diffuse,normal,orm}.png` | [Wooden Wall Cross — Mint](https://mint.gg/free-3d-models/wooden-wall-cross) |
| `assets/world_rework_art/final_rooms/mitten.glb`: варежка дворового события Дня 2; в рантайме использует локально исправленную копию меша | `assets/world_rework_art/final_rooms/mitten_diffuse.png`, `assets/textures/final_world/mitten_{n,orm}.png` | [Knitted Winter Mitten — Mint](https://mint.gg/free-3d-models/knitted-winter-mitten) |

## Заявлено применение ИИ, точный вклад в конкретные каналы не указан

**3DAssets.dev.** Карточки указывают, что при производстве применены
ИИ-инструменты. На основании общего раскрытия нельзя знать, какие из
конкретных мешей, программных заготовок или битмапов созданы генеративно.
Пути ниже фактически встретились в рендерящихся ветках, если не оговорено иное.

| Путь (от корня проекта) | Применение | Карточка автора |
|---|---|---|
| `assets/final_church_assets/cathedral_stone_altar_source.glb` | Каменный алтарь; также производный `cathedral_stone_altar_source_painted.png` в той же папке | [Cathedral Stone Altar](https://3dassets.dev/assets/fantasy-mmo-city-and-townsfolk-cathedral-altar-32fce994) |
| `assets/final_church_assets/iron_chandelier.glb` | Две люстры и части свечей; `iron_chandelier_painted.png` | [Iron Chandelier](https://3dassets.dev/assets/vampire-crypt-and-gothic-cathedral-iron-chandelier-8db8810f) |
| `assets/final_church_assets/wall_artwork_panel.glb` | Деревянные рамы; не печати Met внутри них | [Wall Artwork Panel](https://3dassets.dev/assets/office-lobby-and-facilities-wall-artwork-panel-15e516e9) |
| `assets/final_church_assets/refectory_bench.glb` | Скамейка у окна | [Refectory Bench](https://3dassets.dev/assets/medieval-monastery-and-scriptorium-refectory-bench-4935cab3) |
| `assets/final_church_assets/monastery_votive_table.glb` | Стол с двумя интерактивными свечами | [Altar Table](https://3dassets.dev/assets/medieval-monastery-and-scriptorium-altar-table-87471733) |
| `assets/final_church_assets/monastery_candle_stand.glb` | Парные подсвечники у входа | [Candle Stand](https://3dassets.dev/assets/medieval-monastery-and-scriptorium-candle-stand-2c502e88) |
| `assets/final_church_assets/snow_bracket_lantern.glb` | Наружные кронштейны и дверные фонари | [Bracket Wall Lantern](https://3dassets.dev/assets/alpine-snow-village-bracket-wall-lantern-7fec256d) |
| `assets/final_church_assets/forged_wall_lantern.glb` | Настенный фонарь бокового входа; `forged_wall_lantern_painted.png` | [Lantern Watch Hanging Wall Lantern](https://3dassets.dev/assets/lantern-watch-hanging-wall-lantern) |
| `assets/final_church_assets/bronze_handbell.glb` | Модель рабочего колокольчика на аналое, не источник его звука | [Hand Bell](https://3dassets.dev/assets/enchanted-harp-garden-and-music-sanctuary-hand-bell-5362d6cd) |
| `assets/world_rework_art/final_rooms/stove.glb` | Корпус печи кухни и бани | [Potbelly Stove](https://3dassets.dev/assets/wild-west-frontier-town-potbelly-stove-a2b1b420) |
| `assets/world_rework_art/final_rooms/shower.glb` | Душ, его `shower_{concrete,wood}.webp`. Прежняя производная `assets/textures/finish_library/ceramic.png` оставлена на диске, но её привязки заменены проверенной парой ambientCG | [Shower Wall](https://3dassets.dev/assets/liminal-spaces-kit-shower-wall-0427eaa6) |
| `assets/world_rework_art/final_rooms/wardrobe.glb` | Шкаф жилого крыла | [Wardrobe 2 Door](https://3dassets.dev/assets/bedroom-and-living-room-furniture-wardrobe-2-door-de288b64) |
| `assets/final_church_assets/confession_oak_stool.glb`, `assets/world_rework_art/final_rooms/bed.glb` | Файлы остались, в видимых срезах и производственных сценах привязка не найдена; не считать видимой проблемой | [Stool](https://3dassets.dev/assets/dungeon-room-builder-stool-ec97d5c9), [Single Bed Timber](https://3dassets.dev/assets/bedroom-and-living-room-furniture-single-bed-timber-bf8bfbfb) |

**PSX Bathroom.** [README комплекта](../../assets/models/psx_bathroom/README.txt)
сообщает об использовании вспомогательных ИИ-инструментов, но описывает
построение объектов скриптами Python в Blender и прямо отрицает
генеративное происхождение мешей. Активны полотенца
`assets/models/psx_props/SM_Motel_TowelStack.glb` и
`assets/models/psx_props/SM_Motel_TowelStack_towel_stack_atlas_ps1.png` в бане.
Нельзя определить по этому раскрытию, как сделан каждый пиксель атласа.

Утверждённые сюжетные спрайты и иллюстрации в этот аудит моделей не включены.
Отсутствие отметки в этом списке не заменяет карточку происхождения ассета.
