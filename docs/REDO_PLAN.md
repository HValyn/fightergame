# Art and moveset redo (Phase 2R, added 2026-12-08)

The user played the Phase 1.5 build on the phone: the game feels OK, but **the fighters look cut-and-pasted** (they
are: cutout parts from one AI parts sheet) and **the movesets are too similar**. This plan fixes both before Phase 3.
It does not touch the sim rules in CLAUDE.md; the view still only reads `FighterSim`.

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
