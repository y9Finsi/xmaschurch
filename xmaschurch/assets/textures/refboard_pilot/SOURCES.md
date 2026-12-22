# Текстуры пилота по рефборду

Ни одно фото рефборда не использовано как ассет или как вход генерации. Все материалы ниже взяты из опубликованных 1K JPG источников [ambientCG, CC0 1.0](https://docs.ambientcg.com/license/) и уменьшены детерминированно из исходных карт цвета/шероховатости. Использование и изменение разрешены в коммерческой игре. В проекте только игровые карты, не исходные архивы.

| Ресурс | Источник | Подготовка и масштаб |
|---|---|---|
| `cemetery_powder_color.png` | [Snow 004](https://ambientcg.com/view?id=Snow004), процедурная поверхность 2018 года | 256×256 sRGB, нежёсткий локальный контраст и без запечённого синего света. Период 1,35×1,35 м по XZ. |
| `cemetery_packed_grit_color.png` | [Ground 078](https://ambientcg.com/view?id=Ground078), фотограмметрия лесной почвы | 256×128 sRGB, приглушённые охра и зелень. Пропорции исходника сохранены; период 1,10×0,55 м по XZ. Смешивается с затоптанным снегом, не похож на полосу асфальта. |
| `dream_window_paint_color.png` | [Painted Wood 009 C](https://ambientcg.com/view?id=PaintedWood009C), процедурная поверхность с растровыми элементами 2023 года | 256×256 sRGB, старая нейтральная бежево-серая краска. Трипланар, 1,37 повтора на метр. |
| `dream_window_paint_roughness.png` | Парная Roughness того же [Painted Wood 009 C](https://ambientcg.com/view?id=PaintedWood009C) | 256×256, линейный скаляр. Блеск приглушён, потёртости сохранены. |

Файлы цвета не повернуты, не сдвинуты, не обрезаны. Карты нормалей хранятся отдельно и используют те же период и фазу, см. реестр `normal_pilot`. Цвет и Roughness импортируются без потерь, mipmaps включены. Альбедо подхватывается как sRGB, Roughness и normal map как линейные данные.

Репродукция: `python3 tools/build_refboard_pilot_albedo.py <распакованные оригиналы/> assets/textures/refboard_pilot`. Проверенные оригиналы:

```text
0d466e866faf54bd6d81736646f13fe35de2b466f4adcfbd587a7dddeab4bc37  Ground078_1K-JPG_Color.jpg
2e7cfdfce8691369c5e2997433bc60c01040283c92584202daaf7619df360ed4  PaintedWood009C_1K-JPG_Color.jpg
b60fcabb3f85a85235ed6b9dbea96f4ec4af6ede8ff5db8c3dff9c2a58102217  Snow004_1K-JPG_Color.jpg
51382221fec534381abf41a437e70574b663d842f261c2c3613c7dcaa00c0a57  PaintedWood009C_1K-JPG_Roughness.jpg
```
