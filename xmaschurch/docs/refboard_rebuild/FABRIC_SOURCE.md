# Красная комната: настоящее зерно ткани
- Источник [ambientCG Fabric036](https://ambientcg.com/view?id=Fabric036), CC0 1.0. Официальный архив Fabric036 1K JPG. Ранее использованная C_soft diffuse Francisco Cidade — свободная 128² версия того же albedo; diffuse в проекте не заменён.
- Подтверждение фазы: luminosity Pearson .896 на исходных 128² выборках и .960 при Gaussian σ1.5px, пик в смещении (0,0); любой flip / rotate после оптимальных x/y сдвигов ≤.216 для σ1.5px.
- Fabric036_1K-JPG_Color.jpg SHA-256 d786e4a1c229f96f781667d062817e14fdbf2ffaba81d38f4fcc04c39a0062d4.
- Fabric036_1K-JPG_NormalGL.jpg SHA-256 b9c2153b5f78b8d1ee0529b5d8e3174fa25accb4131e425aa18b808efede4feb.
- Derivative Fabric036_paired_gl.png SHA-256 24188386696c61f15abf05dd4a8edc6e2dfa8280c487d0ded512d930996abc4f. Encoded linear XYZ, BOX 8×8 normalized per texel, 128², no crop/phase/rotation, Godot +Y. At full gain angle from face normal p50 2.03°, p95 4.23°.
- Two scene resources (Dream2/Dream3) share a backing contract; their four sculpted folds use red_room_cloth.tres. Change only those three paths. Godot automatically imports map; preserve existing filters and .09/.24 gains. No mesh, UI, dialogue, choreography, shadow scheme, procedural floor or light changes. Old diffuse-derived map and source notes are retained for revert; do not reference it in these three bindings if candidate passes.
- Prepared separately from Petya's stage; QA owner Lera. Current / final production acceptance is not asserted here.
