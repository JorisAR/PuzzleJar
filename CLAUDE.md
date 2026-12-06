# PuzzleJar

Godot 4.7.2 project. Binary (not on PATH): `D:\GodotGames\_godot_source\native\Godot_v4.7.2-stable_win64_console.exe`.
Design notes and the test harness are in `docs/DESIGN.md`.

## Shipping (web + Android)

The repo is public at github.com/JorisAR/PuzzleJar.

- **Web:** `build/web` is committed and served by GitHub Pages at https://jorisar.github.io/PuzzleJar/
  (`.github/workflows/pages.yml` deploys it on any push to main that changes `build/web`).
- **Android:** the APK lives on the rolling GitHub release tagged `android`, not in git.

Before committing work that should ship:

1. Run `tools\release.ps1`. It bumps the Android version code, exports the Web build to `build/web`
   and a release-signed APK to `build/android/PuzzleJar.apk`. Add `-VersionName 0.2.0` to change the
   visible version. Don't pipe its output into `Select-Object -First N`: that stops the script
   early (after the version bump, before the exports).
2. Commit `build/web` and `export_presets.cfg` together with the change. No AI co-author or
   "Generated with" lines in commit messages.

**Never push without the owner saying so.** Only then run `tools\release.ps1 -Publish`: it checks for
a clean `main`, pushes, and replaces the APK on the `android` release.

## Signing

`keys/` (gitignored) holds the release keystore and `release.json` with its password; the script reads
it. Never print, commit or move these. Losing them means installed copies can't be updated.
