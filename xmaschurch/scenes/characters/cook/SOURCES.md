# Кухарка / Cook

Переиспользуемый 2.5D-спрайт: `res://scenes/characters/cook/cook_3d.tscn`.
Перетащите сцену на пол: высота видимой фигуры по умолчанию ≈1,60 м, точка узла на линии подошв. Сцена не задаёт коллизий, реплик, маршрута или места появления. По умолчанию спрайт поворачивается к наблюдателю вокруг вертикали; в инспекторе можно отключить поворот, выключить автоматический жест или изменить размер. Для кивка по событию вызовите `play_greeting()`.

Альбедо — неизменённые пиксели исходной сборки с единственным кадрированием. Карты влияния костей и материала изготовлены из исходных пользовательских слоёв: `1797647458963.png` (сборка), `1797647498774.png` (голова и очки), `1797647502888.png` (блуза), `1797647508768.png` (руки), `1797647513045.png` (юбка), `1797647525472.png` (ноги). Цвет, карта нормалей и зоны материала следуют одному движению, чтобы не разъезжались манжеты, воротник и очки. Нет моргания, движения губ и звуков.

Движения и текстуры перенесены из утверждённой пробы «Xmaschurch Cook Rig»; освещение заменено на свет игровой сцены (слабый металлический отклик только на кресте). Исходники не публикуются, новых генеративных материалов нет.

### Articulated revision

The new production rig uses the five author-supplied PNGs numbered
`1797647498774`, `1797647502888`, `1797647508768`, `1797647513045`,
`1797647525472` and the existing registered head/hand cutouts. The source
layers from the 1856 × 2122 canvas match the 880 × 2096 author canvas with a
fixed offset of (−440, −26), without resizing. The supplied upper-body
underpainting fills the concealed fabric and button line.

- Seven painted layers: rooted shoes, skirt, torso, head, two sleeves, and clasped hands.
- Art locations: `assets/textures/characters/cook/sliced/rig_v2` (author-sized
  derived layers), `assets/characters/cook_rig_v2_opt` (trimmed runtime
  albedo, layer normals and SDF fields).
- Shared `finish.gdshader`, 24 Hz synced `MovingNormals`, original cross
  material response, rear kitchen artwork and its actual staged turn preserved.
- Production uses real articulated bones and the existing `play_greeting()`
  interface. The old single-sheet shader files remain as historical source.

### Rear cooking revision

The existing 346 × 920 standalone rear drawing is now a seven-layer
production SpriteRig3D (two feet, skirt, torso, head, two sleeves), with
registered 2× editing-canvas pixels rendered at the source's native resolution.
No AI redraw or missing anatomy is synthesized. The original source
source-over composite equals all 211,905 visible RGBA pixels byte-for-byte.
Both cooking and walking retain the original Day 1 cues and authored world
orientation, and the rear rig is suspended when the front is shown.
