# Working on Nok Jhok (for collaborators and their AI assistants)

Repo: https://github.com/HValyn/fightergame · Engine: **Godot 4.7.2** · Language: strictly typed GDScript.

If you are an AI assistant helping a collaborator: read this file, then [CLAUDE.md](CLAUDE.md) (the rules that
aren't obvious from the code) and [docs/GAME_RULES.md](docs/GAME_RULES.md), then the newest entry of the progress log at the bottom of
[docs/RELEASE_PLAN.md](docs/RELEASE_PLAN.md) (what's being worked on right now).

## Work in the source, not in the APK

The 0.1.0 APK can be unpacked, decompiled and repacked (someone already did, nicely). Please don't work that way
any more: a patched APK loses the code comments, skips every test, starts from an old version and can't be merged
back. Work in this repo instead:

1. Clone it, open `godot/` in Godot 4.7.2 (or run `godot --path godot`). Run
   `godot --headless --path godot --import` once after cloning.
2. Make a branch per change (`git switch -c camera-zoom`), commit small steps, push, open a **pull request** to
   `main`. GitHub Actions runs the tests on it. Don't push to `main` directly.
3. Before you push: `scripts/run_godot_tests.sh`, plus the soak and the frame-data audit if you touched
   `scripts/sim/` or `data/characters/` (commands in [README.md](README.md) under Tests).
4. To try it on a phone: `scripts/build_all.sh` (needs the Android export templates, SDK, JDK 17 and a debug
   keystore). Your debug key is fine for testing; the release key stays with the owner.

The owner reviews and merges (with help from their AI assistant). **Design changes** (see below) need
a yes from the owner first: open an issue or a draft PR with screenshots and ask.

## Design decisions (decided; tests encode many of them)

- **Audience: casual players, on phones first.** Free, no ads, no in-app purchases, no grind. Google Play +
  itch.io. Six fighters for 1.0 (Hamza, Bashir, Ali, Sana, Palwasha, Mahnaz), plus story mode.
- **Simple controls for players**: ATTACK (hold or mash = the fighter's auto combo), SPECIAL + direction,
  SUPER, double-tap to dash, hold away to guard. The CPU, tests and tools use classic inputs (punch/kick/heavy,
  stick motions) and reach the same moves. A classic/"advanced" scheme for players is a possible later option,
  not a 1.0 goal.
- **Sim and view are separate.** `godot/scripts/sim/` is pure, deterministic logic: one `MatchSim.step()` = one
  60 Hz frame, no Nodes, no rendering, no wall clock, no global RNG (`randf()` is not allowed there). That's what
  makes replays, rollback netcode and the tests possible. `godot/scripts/view/` only *reads* the sim: camera,
  drawing, effects, sound, input. **Anything that only changes how the game looks belongs in the view** and
  doesn't touch balance.
- **`godot/data/characters/*.json` is the source of truth** for moves and frame data. Changing a number there
  changes the game: measure the result with the tools (`tools/frame_lab.gd`, `tools/frame_audit.gd`,
  `scripts/balance.sh`), don't compute it by hand. CI fails on any infinite combo.
- **Rules guarded by tests**, among others: guard is by position; specials need a fresh press; chains can't
  reuse a move; throws whiff on a stunned fighter; step-in (a short attack sliding in) never works against a
  reeling opponent (it made jab infinites) and only exists when a human with simple controls is in the match (so
  CPU vs CPU balance is untouched). If a test fails, the test is usually right: ask before changing it.
- **Art: cutout rigs** (painted parts posed from the sim every frame), the new v2 designs, covered and modest
  clothes, held weapons drawn separately and attached to the hand. Frame-by-frame AI sprites and 3D were tried
  and rejected. Poses are data (`godot/data/poses/`), timed by the frame data.
- **Animation work in progress (Phase A)**: `PoseBlender` blends between states, curves through key poses,
  strikes accelerate into the hit, overlap makes head/hands/weapon trail. The first hit frame is always exactly
  the authored pose (that's what the hitbox check measures).

## What we took from the modified 0.1.0 APK ("v4 fighter feel")

Thank you, it was a good read. Ported into the current code (view-side, so balance is unchanged):
- **A closer camera**: fighters bigger on screen (a little milder than the APK's, so feet, shadows and the
  background stay clean on wide phones).
- **Hit glow**: a glow and spark bolts on kicks and heavy hits, a small screen flash on heavies.
- **Swing trails for fists and feet**, not only for weapons.

On the roadmap, to decide or measure later (docs/RELEASE_PLAN.md, "Ideas from the v4 APK"): the spinning heavy
kick, an ADVANCED controls option (4 buttons, direction + button normals, Hamza's extra normals), the air-kick
pose, smaller textures for a smaller APK. Not taken as they were: the sim changes (step-in on for everyone and
against reeling fighters, a minimum step-in, closer start positions, Ali's narrower hitboxes, lower jump), because
they break tested rules or change balance; each can come back as its own measured PR.

## Good places to help

- Anything in the current phase of [docs/RELEASE_PLAN.md](docs/RELEASE_PLAN.md) (now: Phase A, smoother
  animation; then Google Play).
- Game feel that lives in the view: effects, camera, UI, touch controls.
- Playtesting on real phones and writing down what felt bad (the most useful thing of all).

Please don't commit APKs, build output or raw AI images (`build/` and `rig_raw/` are git-ignored), and don't
add ads, analytics or network calls.
