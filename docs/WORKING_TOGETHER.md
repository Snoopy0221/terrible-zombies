# Working on Terrible Zombies at the same time

This page is for two people building the game at once without stepping on each other.
Read [HANDOFF.md](HANDOFF.md) first for what the game is and where it stands.

## 1. Get access and set up (once)

1. **Get into the repo.** The owner adds your GitHub account on https://github.com/Snoopy0221/terrible-zombies under Settings → Collaborators. Accept the invite from your email or https://github.com/notifications. The repo is private, so you won't see it until you accept.
2. **Install the tools:**
   - [Git for Windows](https://gitforwindows.org/), which includes Git LFS. Then run `git lfs install` once.
   - Godot **4.8** (standard, not .NET).
   - Optionally [GitHub Desktop](https://desktop.github.com/), if you'd rather click than type.
3. **Clone and open it:**
   ```
   git clone https://github.com/Snoopy0221/terrible-zombies.git
   ```
   Open `project.godot` in Godot and press F5 to play. The first open takes a moment.
4. **To make playable builds,** install the export templates in Godot (Editor → Manage Export Templates → Download), then run `.\tools\build.ps1`. See [CONTRIBUTING.md](../CONTRIBUTING.md).

## 2. Split the work into lanes

Most merge pain comes from two people editing the same file, especially Godot scenes (`.tscn`), which don't merge well.
So each person owns a lane of files. Work inside your lane, and ask before touching the other's.

| | Lane A: Player and weapons | Lane B: Zombies, rounds and map |
|---|---|---|
| **Owns** | `scripts/player/`, `scenes/player.tscn`, `resources/weapons/`, `scenes/ui/ammo_hud.tscn`, `scripts/ui/ammo_hud.gd` | `scripts/zombies/`, `scenes/zombie.tscn`, `resources/zombies/`, `scripts/autoload/round_manager.gd`, `scripts/rounds/`, `scenes/map.tscn`, `scripts/map.gd`, `scenes/ui/round_hud.tscn` |
| **Good tasks** | Shotgun and weapon switching; physics verbs (shove, grab and throw props, crush damage); tuning the knife and pistol | Zombie pooling; a new zombie type (Runner or Brute); baking the navmesh; zombies pushing apart and piling at doors; barricades |

Decide who takes which lane, and swap whenever you like. Just say so first.

### Shared files: small edits, tell each other

Both lanes sometimes need these:

- **`scripts/autoload/config.gd` (tunables) and `scripts/autoload/events.gd` (signals):** only add new lines at the end of the relevant section. Don't reorder or reformat existing lines; that's what makes merges clash.
- **`project.godot`** (input actions, autoloads, settings): change it in the Godot editor, one person at a time. Tell the other person, then commit it on its own straight away.
- **`docs/DEVELOPMENT_TRACKER.md`:** add your entry at the bottom.
- **`scripts/autoload/combat.gd`:** the one damage path. Ask before changing how it works.

### New things go in new files

A new weapon, prop, HUD piece or zombie type gets its own scene and script. You then add one line to instance it in the map or player.
New files never conflict.

## 3. The daily loop

Each piece of work gets its own short branch, merged through a pull request (PR) on GitHub.

**Start of a session:** get the other person's latest work.
```
git switch main
git pull
git switch -c lane-b/zombie-pooling      # lane + task name
```

**While working:** commit small and often.
```
git add -A
git commit -m "Zombies come from a pool instead of being created each spawn"
```

**End of a session, or when a task works:** share it.
```
git push -u origin lane-b/zombie-pooling
```
Then on GitHub, click **Compare & pull request**. The other person gives it a quick look (play it if it's gameplay) and clicks **Merge**.
After a merge, both of you run `git switch main` and `git pull`.

**Merge often.** Aim for every day or two. A branch that lives a week drifts far from `main` and clashes.

With GitHub Desktop, the same loop is: Fetch origin → Pull, then Branch → New branch, then Commit, then Push, then Create Pull Request.

## 4. When something clashes

- **A conflict in a script (`.gd`) or a doc:** Git marks both versions in the file with `<<<<<<<`, `=======` and `>>>>>>>`. Keep the right lines, delete the markers, then commit.
- **A conflict in a scene (`.tscn`):** don't hand-merge it. Keep one person's version, then redo the other change in the Godot editor:
  ```
  git checkout --theirs scenes/map.tscn     # or --ours to keep your own
  git add scenes/map.tscn
  ```
- **Lots of `uid=` changes the first time someone opens a scene in the editor:** that's Godot filling in IDs, and it's expected. Commit them on their own ("Godot: add scene uids") and push quickly, so the other person doesn't make the same change.
- **Stuck:** commit what you have on your branch and push it, so nothing is lost. Then sort it out together.

## 5. Don'ts

- Don't push straight to `main`. Use a branch and a PR.
- Don't both have the same `.tscn` open and edited at once.
- Don't commit the `.godot/` folder or anything in `Builds/` (Git already ignores them).
- Don't change tunables by hard-coding numbers in scripts; put them in `Config` or a `.tres`.

## 6. Releasing a build both of you agree on

When `main` has something worth sharing with players:
1. One person pulls `main`.
2. They run `.\tools\build.ps1 -Bump patch` and commit the new version in `project.godot`.
3. They push.
4. They run `.\tools\build.ps1 -Publish`. This creates a GitHub Release with the zip that players download.
