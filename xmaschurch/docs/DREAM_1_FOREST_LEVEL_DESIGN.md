# Сон 1: тропа и поляна с ёлкой

- **Вход из двора.** Один читаемый просвет после поворота, валежник сбоку вместо камней-коробок. Деревья стоят не вдоль прямого коридора, а группами разной высоты, со свободной полосой для ходьбы.
- **Лес.** Примятый снег и редкие следы ведут через изгиб без стрелок и светящихся меток. Мягкий рельеф и дальние группы закрывают плоский край площадки. Плавный стык со снегом двора; визуальный рельеф и коллизия построены из одной поверхности.
- **Поляна.** Тропа раскрывается. Одна ёлка видна отдельно от леса, пень с топором расположен слева от маршрута, участок перед стволом свободен для разворота и трёх ударов. Свет отделяет ствол и кромку топора, но не превращает снег в светящийся круг.
- **Подбор без угадывания камеры.** Подсказки теперь последовательно ведут к топору и к дереву. Стадия подбора начинается, когда игрок видит топор или дерево; при подходе к пню сбоку срабатывает по близости. Не нужно одновременно наводить камеру на оба объекта. Падение, постановка Ангела, диалог и переход в День 1 сохранены.

[Три сравнения до/после с одной камеры](dream1_forest_evidence/route-before-after.jpg) · [Выход на поляну](dream1_forest_evidence/walk-to-clearing.jpg) · [Топор](dream1_forest_evidence/axe-at-stump.jpg) · [После падения](dream1_forest_evidence/angel-after-fall.jpg).

**Проверка Godot Runtime MCP:** 11 лучей по рельефу и стыку; отдельный тест при входе с западной стороны со взглядом в сторону; полный проход с подходом к поляне справа от кровати до утра (проверены подсказки, порядок подбора, три отдельных удара и переход в храм). Замеры на Apple M4 при 960×540 смешанные: в этом проходе медиана GPU на поляне снизилась с 14,3 до 8,1 мс, на повороте выросла с 9,7 до 13,9 мс. Билд не экспортирован.

## Переход от бутылки к лесу

Пока камера смотрит на бутылку, дымка сгущается и скрывает включение леса. На «Хотя...» камера плавно поворачивается, ближняя часть тропы проявляется первой, а дальняя остаётся в тумане дольше. За спиной и по бокам добавлены низкие снежные гряды и редкие дальние ели; дома после гаража не возвращаются.

[Четыре кадра перехода, включая взгляд назад](dream1_forest_evidence/mist-reveal-sequence.jpg). Godot Runtime MCP зафиксировал включение леса при максимальной дымке, около 50 физических кадров частичного проявления тропы и возврат управления. С этим переходом повторно пройден маршрут до Дня 1; цвет тумана отдельно перепроверен в итоговом прогоне сцены.

### Directional mist (supersedes the earlier fog/track reveal)

The dark garage handoff now enables the actual woods, its collision, and the
packed snow path before the yard first becomes visible. The bottle line does not
touch any of them, the ambient mist, the sky tint or the snow emitter. When the
camera turns toward the trail, a soft, fixed sector of the depth-based yard
mist thins over 3.8 s; fog behind the player and high against the sky remains.
The layer becomes negligible as the player advances into the woods; it is absent
from the first half of the dream and is removed before the Angel cutscene.

The forward and reverse camera frames in
`dream1_forest_evidence/directional-mist-paired.jpg` are actual Godot Runtime
MCP captures at matching cameras, full mist versus open sector. The probe used
the real dig interaction, confirmed woods and ground were enabled before it,
checked stable overall fog/tint and 176 partially open physics frames, and
confirmed return to playable TRAIL. No export.

### Night atmosphere and needle depth

The directional mist is now darker blue-grey and concentrated near the snow.
It keeps residual haze over the far ground without veiling the nearby crowns.
The existing Picea needle atlas now uses a depth-writing cutout only for
Dream 1 forest stands: otherwise the fog sampled the distant background depth
through thin translucent needles and effectively removed large parts of the
boughs. Same tree placements, models, encounters and collisions. Same rule:
the woods are present at wake, and only the player's path-facing sector thins.

Six matched frames plus two stairwell views were captured with Godot Runtime
MCP. [Night fog and needles comparison](dream1_forest_evidence/night-fog-and-needles.jpg).
