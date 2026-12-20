# Known issues

- The navmesh is not baked yet, so `map.gd` bakes it at startup, with a warning. To skip that, select `NavigationRegion3D` in `map.tscn`, click **Bake NavigationMesh**, and re-bake whenever the geometry changes.
- Crawlers (a leg at 0 HP) only move slower; there's no crawl pose until P7.
- Zombies despawn with `queue_free()` instead of returning to a pool, and the RoundManager instances a new zombie for every spawn. Pooling is the next part of P4.
- Zombie health compounds after round 10 but weapons don't scale yet: with only the pistol (40 damage), rounds past ~8 take a lot of shots. That's expected until the shop and upgrades (P6); tune `Config.rounds` if playtests need it sooner.
- A zombie spawned with F1 between rounds isn't part of any round, so the next round doesn't wait for it.
- Running zombies (3.7 m/s) use the same walk animation, just faster.
- The player walks through ragdolls and corpses. Bodies blocking doorways and piling up come in P4.
- The ragdoll's joint limits are rough guesses. Tune the `limit` values in `Zombie._make_layout()` if limbs bend oddly.
- The scenes were written by hand and haven't been opened in the editor yet. On first open, Godot will add `uid=` entries to them; that's expected.
- Doors are 1.4 m wide rather than 1 m, so a 0.4 m-radius capsule (player or zombie) fits through with room for the navmesh.
- The player is placed directly in `map.tscn` for testing. Later, a game scene should spawn the player at `PlayerSpawn`.
