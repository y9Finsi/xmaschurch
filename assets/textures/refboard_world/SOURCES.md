# Отделка основного мира и Сна 1

Рефборд служил визуальным ориентиром. Никакие кадры с рефборда и никакое генерированное изображение не положены в материалы. Карты цвета/шероховатости и NormalGL подготовлены офлайн с сохранением привязки к исходным текстурам.

| Ресурсы | Источник и права | Использование |
|---|---|---|
| `church_masonry_color`, `church_dressed_stone_color`, `church_nave_pavers_color` | [loafbrr, Gothic-Like Structures](https://loafbrr.itch.io/gothic-like-structures), CC0, No Generative AI. Уже используемые локальные UV-текстуры. | 512². Три варианта под одну минеральную гамму; не двигают элементы внутри UV/атласа. Источники roughness, AO и normal не менялись. |
| `church_step_flags_color` | Авторская `assets/models/psx_chapel/textures/temple_flags.png`, существующая в проекте | 128². Подтянута крупная плита ступеней и пола крыла к соседнему полу нефа без изменения линий швов/нормалей. |
| `dream_cast_concrete_color`, `dream_cast_concrete_n` | [ambientCG Concrete 034](https://ambientcg.com/view?id=Concrete034), CC0 | 256×128, 1,10×0,55 м. Настоящая пара цвета и NormalGL. Бетонные пороги, jambs, козырёк и панели вместо модифицированного бумажного зерна; технику сцены и окна не меняет. |
| `dream_frosted_asphalt_color`, `dream_frosted_asphalt_n` | [ambientCG Asphalt 030](https://ambientcg.com/view?id=Asphalt030), фотограмметрия, CC0 | 256², 1,32 м. Ненасыщенный запорошенный асфальт только в протоптанной/укатанной части двора и подхода к гаражам Сна 1. В лесу снег и земля, не тот же асфальт. |
| `vestibule_woven_mat_color`, `vestibule_woven_mat_n` | [ambientCG Fabric 036](https://ambientcg.com/view?id=Fabric036), CC0 | 256², около 0,43 м на период. Матовое волокно на тканевом придверном коврике. Материал воды сохранён отдельно. |
| `shower_glaze_color_roughness`, `shower_glaze_n` | [ambientCG Tiles 002](https://ambientcg.com/view?id=Tiles002) и тихая вариация парного [Concrete 034](https://ambientcg.com/view?id=Concrete034), CC0 | 256². Собран одинаковый период внутренней части плитки без дублирующих швов, с отражением правильной компоненты GL-нормали; RGB = sRGB, альфа = линейная шероховатость. |

Отдельные исходники снега, затоптанного грунта и старой оконной рамы находятся в [пилотном реестре](../refboard_pilot/SOURCES.md). [Лицензия ambientCG](https://docs.ambientcg.com/license/) разрешает изменения и коммерческое применение. Старые уникальные атласы либо привязки к ним не перезаписаны.

Сборка: `python3 -B tools/build_refboard_surface_finishes.py . --originals <папка источников>`. Для новых ассетов нужен оригинальный 1K-JPG каждого указанного материала: папки `Concrete034`, `Asphalt030`, `Fabric036`, `Tiles002` с исходными `*_Color.jpg`, `*_NormalGL.jpg` и `Tiles002_1K-JPG_Roughness.jpg`. Без аргумента `--originals` пересобираются только четыре варианта храмовых материалов.
