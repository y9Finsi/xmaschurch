# Refboard: physically separate roughness inputs

These are the existing approved colors packed with a linear data alpha. The
RGB pixel bytes are identical to the previous color-only inputs. Alpha is
**not opacity**; the consuming material reads it as perceptual roughness.
Import with mipmaps, no alpha border fix or
premultiplication. This shares the color fetch and the exact world-metre UV.
No generative AI was used.

| Packed file | Official CC0 roughness source | Tile | Linear P05 / median / P95 |
|---|---|---|---|
| `snow_powder_color_roughness.png` | [ambientCG Snow004](https://ambientcg.com/view?id=Snow004) | 1.35 × 1.35 m | .890 / .918 / .941 |
| `snow_compacted_color_roughness.png` | [ambientCG Ground078](https://ambientcg.com/view?id=Ground078) | 1.10 × .55 m | .737 / .780 / .808 |
| `dream_asphalt_color_roughness.png` | [ambientCG Asphalt030](https://ambientcg.com/view?id=Asphalt030) | 1.32 × 1.32 m | .761 / .773 / .784 |

[ambientCG license (CC0)](https://docs.ambientcg.com/license/).
The map stores a calibrated dry/frost baseline, not a photographically baked
highlight. Local compressed snow/ice or thin films retain the material's
registered height phase and lower roughness only where the gameplay ground mask
already identifies a tread. Nothing uses diffuse luminance as physical roughness.

Rebuild and verify checksums with:

```
python3 -B tools/pack_refboard_roughness.py \
  --terrain-originals <folder-with-Snow004-and-Ground078-1K-JPGs> \
  --asphalt-originals <folder-with-Asphalt030-1K-JPGs>
```
