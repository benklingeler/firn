# Runbook

| | |
| --- | --- |
| Runs on | The Macs of the people who install it. There is no server |
| Install | `brew install benklingeler/tap/firn`, from [homebrew-tap](https://github.com/benklingeler/homebrew-tap) |
| Version | **About Firn** in the menu, or **Settings…**, General |
| Logs | Quit Firn and start it in a terminal, where it prints its messages: `"$(brew --prefix firn)/Firn.app/Contents/MacOS/Firn"`, or `~/Applications/Firn.app/Contents/MacOS/Firn` if you built it yourself |
| Secrets | None. The release workflow uses the token that GitHub gives each run |
| Ask | [benklingeler](https://github.com/benklingeler) |

## Release

The version is `CFBundleShortVersionString` in `Info.plist`. It comes from the commits: a `fix` raises the last number, a `feat` the middle one, and a breaking change the first. The build number counts the commits and is set by `build.sh`.

1. `scripts/check.sh` passes on `main`, and the working copy is clean.
2. Run `scripts/prepare-release.sh`. It needs [uv](https://docs.astral.sh/uv) and writes `CHANGELOG.md` and `Info.plist` on a branch of its own. Read the changelog and correct it if needed.
3. Push the branch, open a pull request and merge it. The workflow `release` then creates the tag and the release on GitHub.
4. Update Homebrew, as below. Until then, everyone still gets the old version.

### Homebrew

Get the checksum of the new source archive, here for 1.1.0:

```bash
curl -fsSL https://github.com/benklingeler/firn/archive/refs/tags/v1.1.0.tar.gz | shasum -a 256
```

Put the address and the checksum into `url` and `sha256` in `Formula/firn.rb` of [homebrew-tap](https://github.com/benklingeler/homebrew-tap). Try it in the local copy of the tap, then commit and push there:

```bash
cd "$(brew --repository benklingeler/tap)"
brew reinstall --build-from-source benklingeler/tap/firn
brew test benklingeler/tap/firn
```

Check: `brew update && brew upgrade firn` installs the new version, and **About Firn** shows its number.

## Go back

Revert the commit in `homebrew-tap` that raised the version, and push. New installs then get the version before. Whoever has the new one already goes back with:

```bash
brew update && brew reinstall benklingeler/tap/firn
```

Tag and release stay. Settings stay as well, but an older Firn removes keys from the config file that it does not know.

## When something breaks

| Sign | Likely cause | What to do |
| --- | --- | --- |
| No snow, and the menu bar icon is dim | Snow is off, or paused by Low Power Mode or Reduce Motion | The menu names the reason. Both pauses can be turned off in **Settings…**, General |
| No snow, and the icon is normal | Windows cover the whole desktop | Move a window aside |
| No glow | The wallpaper has no compact bright spots, or it is a tiled, video or time-of-day one | Use another picture, or raise **Lights** in Settings |
| No glow, and the log says that the wallpaper is not readable | The picture lies in the folder of another app, which macOS protects | Copy the picture to Pictures and set it from there |
| Flakes ignore the cursor after a macOS update | Apple changed the private `CAEmitterBehavior` | Snow keeps falling. Look at `repeller` in `Sources/Snow.swift` |
| A change in the config file does nothing | The file has an error, and Firn keeps the previous values | The log names the error |
| The release workflow finds no part for the version | `CHANGELOG.md` and `Info.plist` name different versions | Run `scripts/prepare-release.sh` instead of editing the version by hand |
