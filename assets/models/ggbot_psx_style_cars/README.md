# GGBotNet PSX Style Cars (CC0 1.0)

Source: [official creator page](https://ggbot.itch.io/psx-style-cars), free August 2023 ZIP. The official page states CC0 1.0 Universal and no generative AI. [CC0 legal dedication](https://creativecommons.org/publicdomain/zero/1.0/). Author: GGBotNet / ggbot.net.

Only the three models used in Dream 0 and their referenced texture variants are included. Original OBJ, MTL and PNG bytes are unmodified from the author's package. Four derived `_512.png` albedo atlases are local non-generative CC0-compatible texture resizes (128 to 512 px each), retaining the original UV layout, snow, colors and authored markings. Authored overlapping/adjacent UV regions are merged for interpolation; isolated regions use nearest in-island source extension, clipped bicubic and four destination texel gutters to prevent bleed. The four local `.tscn` wrappers assign these derived textures explicitly, use unchanged non-metallic rough material with linear non-repeating texture filtering (no cross-island mipmap filtering), and uniformly scale/center each visual to the unchanged existing parking collider. No AI assets, no added lights, no sounds, no modifications to other dreams.

Official archive SHA-256: db67b0b0fbaa02454a5d000dc9ec1cc53f360e8f41ab44f3fb1c7e8f71e699e4
