# PuzzleJar

Godot 4.7.2 project. Binary (not on PATH): `D:\GodotGames\_godot_source\native\Godot_v4.7.2-stable_win64_console.exe`.
Design notes and the test harness are in `docs/DESIGN.md`.

## How we work here

- **Read first:** `docs/DESIGN.md` has the pillars, how each game works, the code map and how to add a puzzle or a table
  game. Keep it true: change it in the same commit as the code.
- **Feel:** every tap answers at once, with motion and sound. Animations are short (200-400 ms) and never block input.
  Nobody waits for a bot, a timer or a flourish; that goes double for multiplayer.
- **Same everywhere:** reuse what's there before making anything new: `Sheet` for every dialog, `JuicyButton`,
  `ChoiceRow`, `ScrollBox` for anything that may not fit, `HelpSheet` + `core/help.gd` (goal / how / more) for rules,
  `Ui`, `Pal`, `Icons` and `Art` for drawing. No image or sound files: all of it is made in code.
- **Words:** short, plain, friendly. Our own names and themes, never another game's.
- **Fair:** generators prove a level can be done. Tune difficulty for people (slow, imperfect, partial view), not bots.
- **Append-only:** option rows and their choices, `Games.LIST`, `MpGames.all()`. Codes, saves and marbles store positions.
  Bump a game's `gen` when its output or state changes, and `MpMatch.PROTO` when the messages do.
- **Battery:** nothing redraws every frame unless it moves; ambient motion goes through `Fx.lively()`.
- **Table games:** `apply` refuses anything illegal without changing the state, and secrets only leave the host through
  `view_state`.

## Done means

1. `compile_check` passes (after `--headless --path . --import` if there is a new `class_name`).
2. The checks for what you touched pass, and a fixed bug has a check that failed before the fix. The list of checks is
   under "Testing" in `docs/DESIGN.md`. Prefer headless; keep windowed runs short and off-screen (`--position 6000,200`).
3. New or changed screens have been looked at (a `shots` mode), at 720x1280.
4. `docs/DESIGN.md` is up to date.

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
