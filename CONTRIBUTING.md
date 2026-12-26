# Contributing

Bug reports, ideas and pull requests are welcome. For a larger change, open an [issue](https://github.com/benklingeler/firn/issues) first. For a bug, name your macOS version and the Firn version from **About Firn**.

## Start

You need a Mac with Apple silicon, macOS 14 or later, the Xcode Command Line Tools and [Gitleaks](https://github.com/gitleaks/gitleaks).

```bash
scripts/setup.sh
./build.sh install
```

The setup turns on two Git hooks. One checks the commit message, the other uses Gitleaks to look for keys and tokens in what you commit. The second command builds Firn, replaces the one in `~/Applications` and starts it.

## Before a commit

```bash
scripts/check.sh
```

This checks the format and the documents, runs the tests, builds the app and starts it for a moment to see that it snows. `scripts/test.sh` runs the tests alone, and `scripts/format.sh` fixes the format.

The formatter comes with Swift, so its version matters. `.swift-version` names the one that the checks use.

[AGENTS.md](AGENTS.md) lists the folders, the rules and the traps, for people as much as for coding agents.

## Commits

`<type>(<scope>): <subject>`, for example `fix(snow): keep the cursor push local`. The types are feat, fix, docs, style, refactor, perf, test, build, ci, chore and revert. A `!` before the colon marks a breaking change, which here means that old config files stop working. The changelog and the next version come from these messages.

## Pictures

```bash
scripts/media.sh
```

This draws the pictures of the README into `docs/media`: Firn's own windows over a drawn scene, so nothing of your desktop shows. It needs [ffmpeg](https://ffmpeg.org) and a Retina display. Commit only the pictures that had to change, because the video and the GIF are large.

## Security problems

Do not describe the problem in a public issue, because everyone can read it. Open an issue that only says you found one, and the maintainer will arrange a private way to send the details.
