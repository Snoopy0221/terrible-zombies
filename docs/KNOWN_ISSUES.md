# Known issues

- The navmesh is not baked yet, so `map.gd` bakes it at startup, with a warning. To skip that, select `NavigationRegion3D` in `map.tscn`, click **Bake NavigationMesh**, and re-bake whenever the geometry changes.
- One leg at 0 HP and a zombie goes down and crawls face down, hand over hand (it needs both legs to stand). The pull on the trunk is a helper force, so it slides a little smoother than the hands alone would manage.
- Zombies despawn with `queue_free()` instead of returning to a pool, and the RoundManager instances a new zombie for every spawn. Pooling is the next part of P4.
- Zombie health compounds after round 10 but weapons don't scale yet: with only the pistol (40 damage), rounds past ~8 take a lot of shots. That's expected until the shop and upgrades (P6); tune `Config.rounds` if playtests need it sooner.
- A zombie spawned with F1 between rounds isn't part of any round, so the next round doesn't wait for it.
- Running zombies (3.7 m/s) take quick, short physics steps and look more like scurrying than running.
- Standing zombies now physically block the player and shove each other (pelvis and torso are on the zombie layer). Downed zombies and corpses don't block the player.
- The ragdoll's joint limits are rough guesses. Tune `JOINT_LIMIT` in `scripts/zombies/zombie_body.gd` if limbs bend oddly; one-way anatomical ranges are `JOINT_RANGE`; muscle strength per joint is `MUSCLES`, upright strength `UPRIGHT`, and the arm motion `ARM_*` in the same file.
- Blood pools (`addons/active_ragdoll` BloodSystem) assume the floor is at y = 0.
- `scripts/dev/weapons_check.gd` is flaky: it spawns a random look, and the Jogger and Hospital Patient are shorter than the camera (1.6 m), so a level acid stream passes over their heads. Its two acid-reload checks also fail on `main` before the active-ragdoll change.
- The scenes were written by hand and haven't been opened in the editor yet. On first open, Godot will add `uid=` entries to them; that's expected.
- Doors are 1.4 m wide rather than 1 m, so a 0.4 m-radius capsule (player or zombie) fits through with room for the navmesh.
- The player is placed directly in `map.tscn` for testing. Later, a game scene should spawn the player at `PlayerSpawn`.
- Blood decals: the very first shot of a session can leave no marks for about a quarter of a second while `Gore` draws its textures on a worker thread. Decals on a skinned zombie are boxes in a body part's space, so a hole near a joint can smear a little onto the next part when it bends hard.
- A zombie whose legs gave out falls flat for a moment before it pushes up onto hands and knees; it doesn't land kneeling. Holding the hips up while the knees fold under them kept locking the legs straight.
- `zombie_body.gd` overrides `Subject._physics_process`, so the plugin's own reaction loop (and its staged recovery and Impaled state) never runs for zombies; ZombieBody calls its own versions. If the plugin changes again, its new behaviour has to be wired in by hand.
- The lighting (`scenes/world_lighting.tscn`) is tuned for a desktop GPU. On weaker hardware set its `quality` to LOW. There's no in-game graphics menu yet.
