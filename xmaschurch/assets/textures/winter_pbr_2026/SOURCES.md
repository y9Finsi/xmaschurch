# Winter exterior PBR additions

All runtime maps here are 512 px and redistributed under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Use RGB albedo as sRGB; normals (OpenGL Y+), roughness, metallic and AO are linear data. Packed ORM: R=AO, G=roughness, B=metallic.

| Source | Runtime subset | Treatment / use |
| --- | --- | --- |
| [Almighty3D CC0 Seamless PBR Materials Pack](https://almighty3d.itch.io/cc0-seamless-pbr-materials-pack), author Almighty3D, CC0 per author page and ZIP README | `ashlar_limestone_{albedo,normal,orm}.png` | Original albedo/OpenGL/ORM, ashlar buttress blocks in the parish exterior only. |
| Same itch.io pack | `brushed_steel_{albedo,normal,orm}.png` | Original albedo/OpenGL/ORM except a raised G channel for old oxidized hardware (not polished), inside the playable Soviet garage bay. |
| [Poly Haven Asphalt Snow](https://polyhaven.com/a/asphalt_snow), eye-candy.xyz, [CC0](https://polyhaven.com/license) | `asphalt_snow_{color_roughness,normal,ao}.png` | 1K source color/OpenGL/ARM, resized to 512; ARM G packed into color alpha and ARM R extracted as AO. Only visible close to the existing vehicle tracks, tiled at the source's 2 m scale. No distant road, terrain or print-mask changes. |

The 1,584,084-byte itch.io ZIP contained four material families; the terracotta and oak are not installed because the existing colored masonry and wood atlas/trim are a better match. No external shader, script, model, Blender project, archive or executable is added to the checkout.
