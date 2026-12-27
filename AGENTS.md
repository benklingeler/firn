# Firn

A menu bar app for macOS that lets snow fall between the wallpaper and the desktop icons. Swift with AppKit, Core Animation and SwiftUI, without packages and without an Xcode project: `build.sh` calls `swiftc`.

## Commands

| Command | Does |
| --- | --- |
| `scripts/setup.sh` | Turns on the Git hooks and looks for the tools |
| `./build.sh` | Runs the tests and builds `build/Firn.app` |
| `./build.sh install` | Also quits the running Firn, replaces it in `~/Applications` and starts it |
| `scripts/test.sh` | Runs the tests |
| `scripts/check.sh` | Format, documents, tests, build and a short run of the app. Has to pass before a commit |
| `scripts/format.sh` | Formats the Swift files |
| `scripts/media.sh` | Draws the README pictures. Opens windows for about 15 seconds |
| `scripts/prepare-release.sh` | Prepares a release on a branch, see [RUNBOOK.md](RUNBOOK.md) |

## Structure

- `Sources/Config.swift`: the config file, presets and layers. No AppKit, so the tests can use it.
- `Sources/Bloom.swift`: finds the lights of the wallpaper and draws their glow. No AppKit either.
- `Sources/Snow.swift`: `Snowfield`, one snow window for each screen.
- `Sources/Settings.swift`: the settings window. `Sources/main.swift`: menu, timers and the config file on disk.
- `Sources/Brand.swift` and `brand/main.swift` draw crystal, icon and the social card for GitHub. [BRAND.md](BRAND.md) has the rules.
- `Tests/main.swift` is a list of `assert` calls, `Tests/smoke.swift` looks for the windows of a running Firn.
- `demo/main.swift` opens the real windows over a drawn scene for the README pictures.

## Rules

- A new setting needs a default in `Config`, a row in the table of the README and, if people should find it, a control in `Sources/Settings.swift`. Old config files have to keep working; if they can't, the commit is a breaking change.
- `build.sh` has to work without Git and without network, because Homebrew runs it on the source archive of a tag.
- Texts and documents use British spelling, such as colour. The words follow [BRAND.md](BRAND.md).
- A comment with `ponytail:` marks a deliberately simple solution and says when it stops being enough.
- Commits follow Conventional Commits, because changelog and version come from them.
- Never edit by hand: released parts of `CHANGELOG.md`, the version in `Info.plist`, `brand/icon.png`, `brand/icon-small.png`, `brand/social.png`, `brand/mark.svg` and `brand/mark-small.svg`.

## Traps

- A second Firn with the same bundle ID quits at once. If one is installed and running, the app from `build` does not start. `scripts/smoke.sh` shows the way around it.
- Firn reads and completes `~/.config/firn/config.json` on each start. To try something without touching it, set `CFFIXED_USER_HOME` to another folder.
- The first build in a fresh clone, and each change to a drawing, writes the pictures in `brand` again. Commit them only if the drawing changed.
- `assert` does nothing in a build with `-O`. Tests are compiled without it.
- The app has no Dock icon, so tools that look for apps to photograph do not see it. Use `scripts/media.sh`.
- `demo/main.swift` copies a part of `Snowfield.show`, because that one reads the real wallpaper. Change both.
- `CAEmitterBehavior` is private API. Everything that uses it has to survive its absence.

## Done means

`scripts/check.sh` passes. A visible change was looked at on the desktop, and the pictures in `docs/media` still match. A changed command, path or setting is changed in the documents too.
