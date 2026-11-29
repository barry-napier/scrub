<img src="assets/icon.svg" width="64" height="64" alt="">

# Scrub

Frees disk space on your Mac, safely.

**[scrub.bnapier.dev](https://scrub.bnapier.dev)** Scrub finds junk, big old files and
apps you no longer use, and shows you every item before anything goes.

- **Smart Scan.** One button finds junk and large files, and adds up what you could free.
- **Junk.** App caches, logs, Xcode build files, old device backups, the Bin and unfinished downloads.
- **Large & old files.** Big files, or files you have not opened in a year. Sort, filter and preview them.
- **Uninstaller.** Removes an app together with the settings and caches it leaves in your Library.
- **History.** Every removal is logged, and the last clean can be put back from the Bin.
- **Private.** No account, no tracking, nothing leaves your Mac.

Needs macOS 13 or later. Runs on Apple silicon and Intel Macs.

## Safety

A cleaner that deletes the wrong file is worse than no cleaner. These rules
win over every feature, and the tests in `ScrubCore/Tests` check each one:

| Rule | What it means |
| --- | --- |
| S1 | Removed items go to the Bin. Deleting for good is a choice you make each time. |
| S2 | Every clean shows each item, with its size and place, before anything goes. |
| S3 | Nothing in `/System`, `/usr`, `/bin`, `/sbin`, or protected by macOS. |
| S4 | Your documents, photos, mail, keychains and password data are never ticked for you, and most are never removed at all. |
| S5 | Never removes the files of an app that is open. You are asked to quit it first. |
| S6 | Apple apps cannot be removed. |
| S7 | The protected list and your ignore list are checked again just before each removal. |
| S8 | A local log of every removal, with Put Back for the last clean. |
| S9 | Links are removed as links. Scrub never follows them. |

## Full Disk Access

Scrub works without it, but cannot see the Bin and some app folders. To let it
see everything: System Settings > Privacy & Security > Full Disk Access, and turn on Scrub.

## Build

```sh
./scripts/build.sh          # tests, builds, installs to /Applications and opens it
cd ScrubCore && swift test  # just the safety and scanner tests (a few seconds)
```

The tests make a fake home folder in a temporary folder. They never touch
your real files or your real Bin.

`build.sh` signs with your Apple Development certificate, so macOS keeps Full
Disk Access between builds. The project file comes from `project.yml`
(install [XcodeGen](https://github.com/yonaskolb/XcodeGen) to change it).

## Release

Same pipeline as Nudge: GitHub Actions builds, signs, notarizes and publishes
the DMG and the Sparkle update feed.

One-time setup:

1. Make the GitHub repo `barry-napier/scrub` and push to it.
2. Make a Sparkle key for Scrub, and put the public key in `Config/Info.plist`
   in place of `REPLACE_WITH_SPARKLE_PUBLIC_KEY`:
   ```sh
   build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys --account com.barrynapier.scrub
   ```
3. Add the repo secrets listed at the top of `.github/workflows/release.yml`.
   `SPARKLE_PRIVATE_KEY` comes from
   `generate_keys --account com.barrynapier.scrub -x sparkle.key`.

Then ship a version:

```sh
./scripts/ship.sh 0.1.0
```

## Not in this version yet

From the requirements doc, these come in release 2: duplicates, the space
map, leftovers of apps already deleted, login items, the menu bar monitor,
unused language files, and scan reminders.

## License

MIT
