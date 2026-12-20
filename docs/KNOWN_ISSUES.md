# Known issues

- The navmesh is not baked yet. Select `NavigationRegion3D` in `map.tscn` and click **Bake NavigationMesh**. Re-bake whenever the geometry changes.
- The scenes were written by hand and haven't been opened in the editor yet. On first open, Godot will add `uid=` entries to them; that's expected.
- Doors are 1.4 m wide rather than 1 m, so a 0.4 m-radius capsule (player or zombie) fits through with room for the navmesh.
- The player is placed directly in `map.tscn` for testing. Later, a game scene should spawn the player at `PlayerSpawn`.
