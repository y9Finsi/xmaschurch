# Kitchen table

[Wooden Table 02](https://polyhaven.com/a/wooden_table_02) by **Serhii Khromov / Poly Haven**, [CC0 1.0](https://polyhaven.com/license). Downloaded the [creator's 1K glTF and PNG maps](https://api.polyhaven.com/files/wooden_table_02). The files were checked against the provider's MD5 values before conversion:

| Source | MD5 |
|---|---|
| `wooden_table_02_1k.gltf` | `957c5d94784eed976cb4c6f0256a85e7` |
| `wooden_table_02.bin` | `a17c24e5366a0f7ad5522b88a4a9ea85` |
| `wooden_table_02_diff_1k.png` | `0f138cbd018f14e865ee662528d01f73` |
| `wooden_table_02_nor_gl_1k.png` | `dceb3978b88197cccc36cf3e8f7f6505` |
| `wooden_table_02_arm_1k.png` | `ef5790cf13c1cf9547fc45d1acad6d91` |

`wooden_table_02.glb` keeps the artist's 196 triangles and UVs, with a centered floor pivot. The original, worn wood is lightly desaturated, and the photographed roughness range is shifted toward matte. The three maps are downsampled to 512²; NormalGL is normalized after filtering and ARM maintains R=occlusion, G=roughness, B=0 metal. Nearby props continue to rest on the existing footprint. Godot extracts the maps alongside the GLB for texture import; files with that prefix are part of the asset. No generated model or texture was used.
