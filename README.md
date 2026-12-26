<img src="brand/icon.png" width="128" alt="">

# Firn

Firn lets snow fall on your Mac's desktop, lit by your wallpaper. It sits in the menu bar and draws the snow between the wallpaper and the desktop icons, where the wallpaper's lights glow and colour the flakes that pass them.

**Status:** Active. Firn works and gets new versions. Config files from older versions keep working.

![Snow falling over a hillside at night while the moon, the cabin windows and the lamps glow](docs/media/firn.gif)

The picture is Firn's own snow window over a drawn scene. [Full video](docs/media/firn.mp4).

- **Your wallpaper lights the snow.** Bright spots such as a moon, windows or lamps glow and flicker, and flakes take their colour as they pass.
- **It stays out of the way.** Snow falls behind your windows and icons. If you prefer, it falls in front of everything.
- **It has depth.** Small dots far away, crystals in the middle, large blurred flakes in front. You can add layers of your own.
- **It moves with you.** Flakes swerve away from the cursor, and gusts come and go.
- **Set the look, not the numbers.** Settings has a few sliders, such as Light to Heavy or Calm to Stormy. Every single value is in a config file.
- **Keep and share looks.** Save a look as a preset, pick it from the menu and send its file to others.
- **It rests when nobody looks.** Snow pauses when the screen is locked, the displays sleep or windows cover the whole desktop, and by default in Low Power Mode and with Reduce Motion.

## Install

You need a Mac with Apple silicon, macOS 14 or later and the Xcode Command Line Tools.

```bash
brew install benklingeler/tap/firn
```

Homebrew builds Firn on your Mac. `firn` starts it.

From a checkout:

```bash
./build.sh install
```

Builds `build/Firn.app`, copies it to `~/Applications` and starts it. `./build.sh` alone only builds.

There is no app to download, because Firn is not signed with an Apple developer certificate and macOS would block it. The checks run on macOS 27; versions 14 to 26 are not covered by them.

## Use

The first launch opens Settings. After that Firn lives in the menu bar, and opening the app again brings Settings back.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/settings-dark.png">
  <img src="docs/media/settings-light.png" width="480" alt="Firn Settings, Snow tab: weather, sliders for amount, flake size, fall speed, visibility and depth blur, and the shape and colour of the flakes">
</picture>

Changes apply as soon as a control rests. Some controls set several values of the config file at once: Gusts sets strength and frequency, Cursor push strength and reach, Glow brightness and flake colouring, Flakes the shapes of all layers. **Reset to Defaults…** under General puts every setting back and keeps your presets.

With the weather set to Blizzard:

![The night scene in a blizzard](docs/media/blizzard.jpg)

### Presets

A preset is a look saved under a name. The Presets section of the settings window saves the current look, switches to a saved one, shares it and imports one from a file; saved presets are also listed in the menu bar menu.

Each preset is a JSON file in the `presets` folder next to the config file, written like the config file, so sending that file shares the preset. It holds the look only: snow on or off, placement and the two pause settings stay as they are on your Mac. A file may list only some settings; the rest take their defaults. A flake picture is stored as its path and shows only where that file exists. `madeWithVersion` names the Firn version that wrote the file.

### Layers

The snow is drawn in layers, by default `far`, `mid` and `near`. The Layers section of the settings window adds a copy of the chosen layer or removes it; in the config file, add or delete an entry under `layers` with any name. Values left out of a layer are filled in. Layers are ordered from far to near by flake size, so the one with the largest flakes is in front.

### Config file

Every single value is in `~/.config/firn/config.json`, which is created on first launch and reloads within 2 seconds of saving by hand. The app keeps the file complete: missing keys are added with the defaults from `Sources/Config.swift`, unknown keys are removed.

| Key | Meaning |
| --- | --- |
| `enabled` | Snow on or off |
| `weather` | `flurry`, `steady` or `blizzard`; multiplies density, speed and wind (called `preset` before 1.1.0, old files are converted) |
| `density`, `speed`, `size`, `blur` | Global multipliers |
| `wind` | Sideways drift in points per second, positive blows right |
| `gustStrength`, `gustEverySeconds`, `gustDurationSeconds` | Extra wind that swells and eases back |
| `opacity`, `tint`, `tintVariation` | Overall transparency, colour as `#RRGGBB`, random colour spread |
| `depthSteps` | Extra depth planes between far/mid and mid/near, each blended and randomized |
| `randomness` | Random spread of size, blur, speed and opacity per plane; 0 = exact values |
| `cursorStrength`, `cursorRadius` | How hard and how far flakes swerve away from the cursor; strength 0 = off |
| `bloom`, `bloomThreshold`, `bloomRadius` | Glow around the wallpaper's light sources: strength (0 = off), how bright a pixel must be to count as a light (0 to 1), glow radius in points |
| `bloomFlicker` | How far the glow of each light dims and returns on its own rhythm (0 to 1); 0 = steady |
| `bloomTint` | How much the lights colour the flakes passing them (0 to 1); 0 = off |
| `placement` | `desktop` (behind windows) or `above` (over everything) |
| `pauseInLowPowerMode`, `respectReduceMotion` | Stop snowing in those system states |
| `flakeImage` | Path to a PNG used instead of the drawn crystal |
| `layers.<name>` | Per layer: `shape` (`crystal` or `dot`), `size`, `sizeVariation`, `fallSpeed`, `speedVariation`, `flakesPerSecond` (per 1000 pt of width), `blur`, `opacity`, `tumble`, `windFactor` |

### Limits

The glow follows the wallpaper. It is recalculated within 2 seconds when the picture, its file or its scaling (fill, fit, stretch, centre) changes, and when you switch Spaces. Only compact spots that stand out from their surroundings glow, so a bright sky or a white background stays as it is. Tiled, video and time-of-day wallpapers are not supported.

The cursor effect uses a private Core Animation API (`CAEmitterBehavior`). If a macOS update removes it, the effect switches off and the snow keeps falling.

## Documentation

[CHANGELOG.md](CHANGELOG.md) lists what changed in each version. [BRAND.md](BRAND.md) has the name, the crystal, the colours and the words, and `brand/index.html` shows them drawn.

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to build and test, [RUNBOOK.md](RUNBOOK.md) how to release and what to do when something breaks. The [Code of Conduct](CODE_OF_CONDUCT.md) applies to everyone.

## License

Firn is under the [MIT License](LICENSE). It uses only what macOS brings along, no third-party code.
