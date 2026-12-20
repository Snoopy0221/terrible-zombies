# Working on Terrible Zombies together

Godot 4.8 (standard build, GDScript, Jolt physics). New to the project? Read [docs/HANDOFF.md](docs/HANDOFF.md) first, and [docs/WORKING_TOGETHER.md](docs/WORKING_TOGETHER.md) if two of you are working at once. The design lives in [docs/DESIGN.md](docs/DESIGN.md), progress in [docs/DEVELOPMENT_TRACKER.md](docs/DEVELOPMENT_TRACKER.md), and known problems in [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md).

## First-time setup

1. Install [Git for Windows](https://gitforwindows.org/) (it includes Git LFS) and Godot 4.8. If you'd rather click buttons, [GitHub Desktop](https://desktop.github.com/) does everything below.
2. Run `git lfs install` once.
3. Clone the repo and open `project.godot` in Godot. The first open takes a moment while Godot rebuilds its `.godot/` cache.
4. Press F5 to play. The controls and dev hotkeys are shown in the top-left overlay.

## Daily loop

```
git switch main
git pull
git switch -c my-feature        # one branch per task, e.g. zombie-pooling
# ...work, commit often...
git add -A
git commit -m "Zombies return to a pool instead of being freed"
git push -u origin my-feature
```

Then open a pull request on GitHub, have the other person look it over, and merge it into `main`. Keep branches short: merge every day or two.

## Avoiding scene conflicts

`.tscn` files are text, but if two people edit the same scene at the same time, the merge usually breaks it.

- **Say which scene you're working on** before you open it. Rough ownership right now:
  - `scenes/map.tscn`: level layout
  - `scenes/player.tscn` and `scripts/player/`: player and weapons
  - `scenes/zombie.tscn` and `scripts/zombies/`: zombies
- **Make new things their own scenes** (weapon, HUD, prop) and instance them into the map, instead of building inside `map.tscn`.
- **If a scene comes out mangled after a merge,** keep one person's version (`git checkout --theirs` or `--ours` on that file) and redo the other change in the editor.
- **Re-bake the navmesh** after changing the map, and tell the other person you did.

## Conventions

- Tunables go in `scripts/autoload/config.gd`, not as magic numbers in scripts.
- All damage goes through `Combat.apply_hit()`.
- Systems talk through signals on the `Events` autoload.
- Commit the `.uid` files Godot creates next to scripts; they keep references working.
- Large art and audio (png, glb, wav and so on) is stored with Git LFS automatically; see `.gitattributes`.

## Builds and releases

Make a playable Windows build (no Godot needed to run it) from the project folder in PowerShell:

```
.\tools\build.ps1
```

Each successful build lands in its own folder under `Builds\`, named `v<version>_<date>_<time>_<commit>`, with the game as a single `TerribleZombies.exe`, a `BUILD_INFO.txt`, and a zip ready for GitHub Releases. Failed exports never reach `Builds\`. `Builds\LATEST.txt` names the newest one. Builds stay on your PC (they're ~100 MB and ignored by Git).

- The version lives in `project.godot` (Project Settings > Application > Config > Version) and shows in the game's top-right corner.
- `.\tools\build.ps1 -Bump patch` (or `minor`, `major`) raises the version first; commit `project.godot` afterwards.
- `.\tools\build.ps1 -Debug` makes a debug build with the dev overlay and hotkeys on. Release builds hide them so players can't skip rounds.
- `.\tools\build.ps1 -Publish` also creates a GitHub Release `v<version>` with the zip attached. It refuses if there are uncommitted changes, unpushed commits, or the tag already exists. Without `-Publish`, nothing is uploaded.
- If Windows says the script can't run, start PowerShell with `powershell -ExecutionPolicy Bypass -File .\tools\build.ps1`.
- Godot is found at the Steam install path; elsewhere, pass `-Godot <path to godot exe>` or set `$env:GODOT`. Godot's Windows export templates for 4.8 must be installed (Editor > Manage Export Templates).

To release by hand instead: on GitHub, Releases > Draft a new release, tag `v<version>`, and drag in the zip from the build folder.
