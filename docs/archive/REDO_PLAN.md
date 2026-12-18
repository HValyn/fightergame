# Art and moveset redo (Phase 2R, added 2026-12-08)

The user played the Phase 1.5 build on the phone: the game feels OK, but **the fighters look cut-and-pasted** (they
are: cutout parts from one AI parts sheet) and **the movesets are too similar**. This plan fixes both before Phase 3.
It does not touch the sim rules in CLAUDE.md; the view still only reads `FighterSim`.

## Version 2 (2026-12-14): the six newly designed, weapons apart
Version 2 lives beside version 1; nothing old is overwritten. `RIG_ART=v2` switches every tool in `tools/rig_art/`.

1. Prompts: `rig_prompts.py v2` writes `prompts/V2_PROMPTS.md` from `roster.toml` (`v2_look`, `cover`, `anatomy`) and
   `weapons.toml`. References are made with **nothing attached**; the parts sheet attaches the new reference. Pictures go in `rig_raw/v2/<id>/` and `rig_raw/v2/weapons/`.
2. `RIG_ART=v2 python tools/rig_art/cut.py <id>`, label, `RIG_ART=v2 ... pivots.py <id>`, `RIG_ART=v2 ...
   build_rig.py <id>` -> `godot/assets/rigs_v2/<id>/`, at 4 texture px per world px (version 1 has 2, soft on a phone).
3. `RIG_ART=v2 python tools/rig_art/weapon.py --all` -> `godot/assets/weapons_v2/`.
4. Compare: `godot --path godot -- --art=both --autoplay --p1=hamza --p2=hamza` (player 1 new, player 2 old), or the
   FIGHTER ART row in the options (it appears once `rigs_v2` has a fighter). Anything without new art shows the old.

What made version 1 look cut and pasted, seen on its sheets: holes and cut lines drawn at the joint ends, open hands
that can't hold anything, and soft textures. The version 2 prompts ask for filled joints and a closed hand.

**First round of pictures (2026-12-14), not used:** with the old picture attached, the model copied it: Hamza, Ali and
Bashir came back nearly unchanged, Sana kept her third arm and one Mahnaz has three legs. So the second round is a
new design from words only (user's decision). **Clothes are covered, for a Pakistani audience**: Bashir wears a kurta
and shalwar (no more bare chest and langot), the women have loose tunics, long sleeves and a covered neck. Palwasha's
bare hip in version 1 is a skin-coloured circle drawn on her pelvis piece (`rigs/palwasha/parts/pelvis.png`).

**Second round (2026-12-14), chosen by Claude on the user's request:** two complete families came back: a bold, simple
one (wide `.jpg`) and a detailed one with more movement (1024x1536 `.png`). All six `reference.png` come from the
second, so the style matches. Mahnaz came out much lighter than her design, so her skin was darkened in
`reference.png` (the original stays next to it). The unused pictures stay in the same folders.

**Parts sheets (2026-12-14):** cut, labelled, jointed and built by Claude. The sheets draw some limbs too small or too
wide, so each part's `scale` / `scale_x` in `rigs_v2/<id>/pivots.json` was measured against the reference, which the
assembled fighter now matches. New optional keys there: `fixes` (erase or paint over drawing faults such as skin ovals
at a sleeve's end), `at`, `z`, `trim_end` (see `pivots.py`). Compare with `_assembled.png` (git-ignored).

## Art: what was tried
The user judged the cutout fighters "cut-and-paste" looking (2026-12-08). A 3D route (image-to-3D model, Blender toon
render to sprites) was piloted on Hamza and **rejected** on 2026-12-10: the cutouts feel more personal. The cutout rig
stays; the fixes are the polish pass below and **weapons** (`docs/WEAPONS.md`). The 3D code is in git history only.

## Cutout polish pilot (after the 3D no-go, 2026-12-10)
The 3D pilot showed the cutouts' strength: they *are* the approved illustration. The "cut-and-paste" look comes from
how the parts are joined and moved, not from the art itself. Hamza first, then the user judges a side-by-side again:
1. **Joints**: parts overlap at the joints with rounded ends tucked under the neighbour (no gaps, no hard cut edge
   swinging into view). Tool side (cut/build) where possible, prompt side (parts sheet) where the art lacks overlap.
2. **One outline and one light** for the whole fighter, drawn by the view around the assembled silhouette, so
   per-part outlines and lighting don't mark every seam.
3. **Motion craft**: eased poses with anticipation and overshoot, squash and stretch on hits, smears on fast
   strikes, torso/kameez bend (mesh), hand/head swaps. Still a pure function of sim state (rollback-safe).


**Update 2026-12-10 (same day):** the user went further: **weapons** for the fighters (punches are too short and look
pasted). Hamza now fights with a bamboo kite-catcher's pole, two-handed, with the outline, cooler far limbs,
follow-through and swing smears; see `docs/WEAPONS.md`. The motion-craft items above still apply to every fighter.
A separately drawn hands sheet was tried the same day and rejected (the user hated the hands).

## Movesets: why they feel the same
All six were built from one template: 8 normals (jab, low jab, mid punch, overhead, kick, low kick, heavy kick,
sweep), 3 specials (neutral / forward / down) and a super. With simple controls the player never sees most normals.
What they actually feel is: **the auto combo, the specials, the super and how the fighter moves**. Those are what
have to differ, by *mechanic*, not by damage numbers.

### Rules for the redesign
- **One signature mechanic per fighter** that nobody else has and that shows on screen within 10 seconds.
- **Same direction = same role** across the cast, so a casual player learns the buttons once:
  SPECIAL alone = the signature move · forward = get in · down = defence / anti-air · back = utility (unique).
  Four specials per fighter (back + special is new for everyone but Palwasha).
- **Auto combos differ in shape**: length, reach, rhythm and the *ender* (launch, wall splat, throw, knockdown,
  projectile). Mashing as Bashir should feel nothing like mashing as Sana.
- **Movement is identity**: walk speed, jump arc, dash type (run, hop, air dash, double jump, none).
- Trim the normals to what the auto combos, the CPU and the tutorial use. Fewer moves, more distinct.

### Draft identities (for the user to react to; nothing is built yet)
**Superseded by `docs/briefs/` (2026-12-09)**, which fixes overlaps in this table (Hamza/Sana double jump and
side-switch, Hamza/Mahnaz pull, Bashir's down special). Kept for history.

| Fighter | Signature | Auto combo | Movement | Specials (neutral / fwd / down / back) |
|---|---|---|---|---|
| Hamza, rooftop runner | **Kite string tether**: the charkhi hit *pulls* the opponent to him (exists; make it the centre of his game) | fast 5-hit flurry, low damage, ends in a knockdown kick | runs instead of walking, air dash | tether pull / rooftop dive kick / patang uppercut (invincible) / wall-run flip over the opponent |
| Bashir, akhara grappler | **Command grab** that beats blocking; armour on his big moves | slow 2 slaps, then a throw (mashing grabs) | slow, no dash, heavy jump, shoulder charge | Dhobi Pachhar grab / armoured charge / ground pound (shockwave along the floor, hits low) / catch: eats a projectile |
| Ali, karateka | **Charge**: hold SPECIAL for a bigger Kiai Wave | clean 4-hit with a launcher ender | balanced | Kiai Wave (hold to charge) / whirlwind kick / rising uppercut / focus: next special powered up |
| Sana, taekwondo rider | **Fights in the air**: double jump and an air auto combo | kicks only, launches, she follows into the air | fast, double jump, slide | tornado kick / bike charge through the opponent (ends behind) / Kick Start anti-air / sky axe overhead |
| Palwasha, squash zoner | **The ball off the wall** (done) | short, pushes the opponent away | quick back-dash | boast / drop shot (slow rolling low ball) / racquet rise / back wall drive |
| Mahnaz, counter-fighter | **Parry** (done) | medium, ends in a wave push | glides, a bit slow | tide turn parry / crashing wave / waterspout / undertow: pulls the opponent in |

New sim features this needs, each with tests and the determinism/rollback soak (the tether pull and the parry
exist already): command grab (as a
special), hold-to-charge specials, air specials and an air auto combo, a run, `wall_bounce` / `ground_bounce` (on
the CLAUDE.md "not simulated yet" list), projectile catch. After each fighter: frame-data audit, `hitbox_check`,
`balance.sh`, `casual_check.gd`, and a distinctness check (the CPU-vs-CPU win/loss pattern and which moves deal the
damage should differ per fighter).

## Order of work
1. **Fighter briefs** (`docs/briefs/`): one page per fighter. Waiting for the user's review.
2. **Weapons** per fighter (`docs/WEAPONS.md`); Hamza done.
3. **Sim features** for the new movesets (list above), tested on the current rigs.
4. **Per fighter**: new JSON → weapon + poses for every move → measure (audit, hitbox_check, balance) → CPU tuning.
5. Then the old Phase 2 leftovers (voice grunts, endings) and Phase 3.

## What the user does
- Review the briefs and the weapon questions; one hands-free judgement per fighter after it's built.
