<img src="brand/icon.png" width="128" alt="Firn app icon">

# Firn

Snow on your desktop, lit by your wallpaper. It falls between the wallpaper and the desktop icons, and the wallpaper's lights glow and colour the flakes that pass them. Menu bar app, no Dock icon.

![Snow falling over a hillside at night while the moon, the cabin windows and the lamps glow](docs/media/firn.gif)

The picture is rendered by `demo/main.swift`: Firn's own snow window over a drawn scene. [Full video](docs/media/firn.mp4).

## Install

```bash
brew install benklingeler/tap/firn
```

Homebrew builds Firn on your Mac, which takes Apple silicon, macOS 14 or later and the Xcode Command Line Tools. `firn` starts it.

From a checkout:

```bash
./build.sh install
```

Builds `build/Firn.app`, copies it to `~/Applications` and starts it. `./build.sh` alone only builds. The first launch opens Settings; after that Firn lives in the menu bar, and opening the app again brings Settings back.

## Brand

`brand/index.html` is the brand sheet: name, crystal, wordmark, app icon, colours, type and voice. The icon and the crystal are drawn in code (`brand/main.swift`, `Sources/Brand.swift`); the build writes the icon into the app and refreshes `brand/icon.png` and the SVGs of the crystal.

## Config

<img src="docs/media/settings.png" width="296" alt="Firn Settings window, Snow tab">

**Settings…** in the menu bar menu opens a window with a few controls that describe the look (amount, flake size, gusts from calm to stormy, glow and so on); changes apply as soon as the control rests. Some controls set several values of the config file at once: Gusts sets strength and frequency, Cursor push strength and reach, Glow brightness and flake colouring, Flakes the shapes of all layers. **Reset to Defaults…** under General puts every setting back and keeps your presets.

Every single value is in `~/.config/firn/config.json`, which is created on first launch and reloads within 2 seconds of saving by hand. The app keeps the file complete: missing keys are added with the defaults from `Sources/Config.swift`, unknown keys are removed.

| Key | Meaning |
|---|---|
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

`weather` set to `blizzard`:

![The night scene in a blizzard](docs/media/blizzard.png)

### Layers

The snow is drawn in layers, by default `far`, `mid` and `near`. The Layers section of the settings window adds a copy of the chosen layer or removes it; in the file, add or delete an entry under `layers` with any name. Values left out of a layer are filled in. Layers are ordered from far to near by flake size, so the one with the largest flakes is in front.

### Presets

A preset is a look saved under a name. The Presets section of the settings window saves the current look, switches to a saved one, shares it and imports one from a file; saved presets are also listed in the menu bar menu.

Each preset is a JSON file in the `presets` folder next to the config file, written like the config file, so sending that file shares the preset. It holds the look only: snow on or off, placement and the two pause settings stay as they are on your Mac. A file may list only some settings; the rest take their defaults. A flake picture is stored as its path and shows only where that file exists.

## Versions

The version is `CFBundleShortVersionString` in `Info.plist` (major.minor.patch): raise it with every change that users notice, and the major number when old config files stop working. The build number counts the commits and is set by `build.sh`. **About** in the menu shows both, the General section of the settings window shows the version, and every preset file records the version that wrote it as `madeWithVersion`.

## Behaviour

The glow follows the wallpaper. It is recalculated within 2 seconds when the picture, its file or its scaling (fill, fit, stretch, centre) changes, and when you switch Spaces. Only compact spots that stand out from their surroundings glow, so a bright sky or a white background stays as it is. Tiled, video and time-of-day wallpapers are not supported.

Snow pauses when the screen is locked, the displays sleep, or windows cover the whole desktop.

The cursor effect uses a private Core Animation API (`CAEmitterBehavior`). If a macOS update removes it, the effect switches off and the snow keeps falling.
