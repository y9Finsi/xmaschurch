# Источники нового рельефа

[Входные и итоговые SHA-256, страницы и файлы](provenance.json). Для Poly Haven дополнительно сверена опубликованная MD5 конкретных карт 1K. Нормали не строились из RGB-альбедо. Разрешение коммерческого применения проверено у издателей.

| Источник | Использовано |
|---|---|
| [Poly Haven: Dark Wood](https://polyhaven.com/a/dark_wood), [Rusty Iron](https://polyhaven.com/a/rusty_iron), [CC0](https://polyhaven.com/license) | Парные GL-карты для прежних альбедо органа, аналоя, притвора и защитного экрана печи, 128–256 px. |
| [Painted Plaster Wall](https://polyhaven.com/a/painted_plaster_wall), [Wood Table Worn](https://polyhaven.com/a/wood_table_worn), [Rough Linen](https://polyhaven.com/a/rough_linen), [Rounded Square Tiled Wall](https://polyhaven.com/a/rounded_square_tiled_wall) | Те же источники, что у authored GLB спальни и кухни. Соответствующие GL-карты 256 px. [Исходное авторство](../../assets/world_rework_art/house_rooms/PROVENANCE.md). |
| [Painted Wooden Bench](https://polyhaven.com/a/painted_wooden_bench), [Wooden Bucket 01](https://polyhaven.com/a/wooden_bucket_01), [Wooden Spoon](https://polyhaven.com/a/wooden_spoon) | Парные GL Normal и ARM исходных скачиваемых моделей, 256 и 128 px. |
| [Metal 013](https://ambientcg.com/view?id=Metal013), [Metal 050 C](https://ambientcg.com/view?id=Metal050C), [Leather 014](https://ambientcg.com/view?id=Leather014), [Snow 004](https://ambientcg.com/view?id=Snow004), [ambientCG CC0](https://docs.ambientcg.com/license/) | Карты NormalGL из тех же архивов 1K: бронза, олово, переплёт, влажный снег. |
| [Cor-sys: North Atlantic Winter Pack](https://cor-sys.itch.io/north-atlantic-winter) | Исходные Realistic Low GL/ORM существующих двери, дров, дровника, ветки и сугроба. Лицензия разрешает коммерческий проект, включая его исходники, но не отдельную перепродажу, раздачу или публикацию как пакета ассетов. Оригинальные файлы не приложены к проекту. |
| [Mint: Knitted Winter Mitten](https://mint.gg/free-3d-models/knitted-winter-mitten), CC0 | Уменьшенные GL/ORM той же модели, не перенос на другой UV. |
| Авторские материалы проекта | Плиты: неглубокий профиль от существующих линий швов. Балки/лестница: собственное поле волокон и трещин. Для унаследованных ассетов условия автора не объявляются заново. |

Внешние референсы, **без импорта**: [Kenney Nature Kit, CC0](https://kenney.nl/assets/nature-kit) для экономных лесных силуэтов; [Medieval Wall 01](https://polyhaven.com/a/medieval_wall_01) и [Stone Block Wall](https://polyhaven.com/a/stone_block_wall) для характера кладки. Новые модели не заменяли существующие: согласованные размеры, UV, крепления и коллизии принесли больше пользы.

Для пересборки карт положить в отдельную папку точные исходники из реестра: Poly Haven JPEG и JSON API https://api.polyhaven.com/files/ с именем ассета, ZIP 1K JPG ambientCG, только соответствующие исходные GLB Mint/Cor-sys. Из копии проекта: `python3 tools/build_final_world_relief.py /path/to/source-files .`. Нужен Pillow. Инструмент не скачивает данные. Он меняет игровые производные карт и параметры существующих GLB, а не сценарии или физику. Ресурсы в этом отчёте разрешены к использованию в данном проекте, не предлагаются как новый самостоятельный набор.
