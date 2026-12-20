# Builds

Playable Windows builds made by `tools/build.ps1`. Each build gets its own folder:

```
Builds/
  v0.4.0_2026-12-20_1432_2d42f9b/
    TerribleZombies.exe                      the whole game in one file (no Godot needed)
    BUILD_INFO.txt                           version, date, commit, what changed
    TerribleZombies-v0.4.0-windows-x64.zip   the exe + BUILD_INFO, ready for GitHub Releases
  LATEST.txt                                 name of the newest build folder
```

The folder name is `v<version>_<date>_<time>_<commit>`, with `-dirty` on the end if there were uncommitted changes when it was built.

Only this README and `.gdignore` are in Git; the builds themselves are too big and stay on your PC. Share them through GitHub Releases instead (see "Builds and releases" in CONTRIBUTING.md).
