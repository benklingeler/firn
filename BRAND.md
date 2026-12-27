# Brand

Firn has one world, the night the snow falls in. This page is the short version of the brand sheet, `brand/index.html`, which shows everything drawn. Open it in a browser.

## Name

**Firn**, with a capital F, in every language. Firn is snow that has outlasted its winter: the grainy layer on a glacier, between fresh snow and ice. The app, the menu bar item and the settings folder all carry this one name.

## Mark

A snow crystal with six arms. Each arm carries its two branches on the right side only, so every arm is an F. It is drawn in `Sources/Brand.swift`.

- Always one colour, with a stroke of 13% of the radius and round ends.
- Under 128 px it keeps one branch per arm and a stroke of 19%. This is the menu bar icon.
- Never mirror it: the F would read backwards.
- Next to the wordmark (`brand/wordmark.svg`) it stands twice as tall.

## Icon

The app icon is snow as a halftone on a flat tile of Night. Flakes are small at the top and grow downwards until they pack into firn. One lamp lights the flake it stands on and its six neighbours, so seven Lamplight flakes form a hexagon like the crystal, and its light makes the flakes around them larger. The lamp itself is not drawn: you see it only on the snow, as on the desktop.

- Flat: no gradients, glows, shadow or rim. macOS draws the edge of the tile.
- The lamp lights exactly seven flakes, at every size, and nothing else carries Lamplight.
- Small icons get fewer, larger flakes, not a scaled copy: 11 across from 128 px, 7 at 64 px, 5 at 32 px and 4 at 16 px.

`Halftone` in `Sources/Brand.swift` holds the geometry, and `brand/main.swift` draws the icon from it. The picture GitHub shows for a link to the repository, `brand/social.png`, stretches the same halftone across the width of the card under the wordmark and the line "Snow on your desktop, lit by your wallpaper." GitHub takes it only by hand, under Settings, General, Social preview.

## Colours

| Name | Hex | For |
| --- | --- | --- |
| Night | `#0D1730` | Backgrounds, the icon tile, text on Snow |
| Snow | `#E8F0FF` | The crystal, text on Night, the default flake colour |
| Lamplight | `#FFB454` | The one accent, on Night: the dot on the i and the lamps |
| Ember | `#CC7408` | Lamplight on light backgrounds and under white text, such as the controls in Settings |
| Dusk | `#1B2748` | Raised surfaces and rules on Night |
| Frost | `#9FB0D6` | Secondary text on Night |

Night carries the brand, Snow sits on it, and Lamplight stays small: about 62, 30 and 8 parts.

## Type

The system font of the Mac, SF Pro: semibold for titles, regular for everything else. Numbers in tables use the monospaced system font. No second typeface.

## Layout

- The snow is the picture. No text, logo or button lies over it.
- Settings is one narrow window with tabs, in the standard controls of macOS. A slider names both of its ends, such as Light and Heavy.
- Brand pages have a single left-aligned column, with pictures on tiles of Night, Dusk or Snow.

## Words

Quiet, plain and short. Name a setting by what you see, say what is happening in a few words, and leave the weather jokes out: "Paused in Low Power Mode", not "Brr! Your snow is taking a little break".
