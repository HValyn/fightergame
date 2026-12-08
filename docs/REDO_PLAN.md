# Art and moveset redo (Phase 2R, added 2026-12-08)

The user played the Phase 1.5 build on the phone: the game feels OK, but **the fighters look cut-and-pasted** (they
are: cutout parts from one AI parts sheet) and **the movesets are too similar**. This plan fixes both before Phase 3.
It does not touch the sim rules in CLAUDE.md; the view still only reads `FighterSim`.

## Why the current art looks jarring
- Every part is a separate flat painting with its own lighting and outline. Rotating them at the joints shows seams,
  caps and stretched clothes. A kameez can't bend at the waist, a shalwar can't fold, a face never turns.
- Poses are rotations of the same 11 pieces, so every move has the same silhouette and stiff "paper doll" motion.
- Tool fixes can lower this ceiling (mesh deformation, more parts) but can't remove it. We tried frame-by-frame AI
  drawings in version 3 and dropped them because the character changed from frame to frame.

## Recommendation: 3D models rendered to 2D sprites (the Dead Cells / Guilty Gear-lite route)
Build each fighter once as a 3D model, animate it with real motion, and **render it to sprite frames** with a toon
(cel) shader and ink outlines. In the game they are still 2D sprites, so the view, the camera and phone performance
stay as they are.

Why this solves both problems:
- **Consistency for free**: every frame is the same model, so no drift between frames and no seams.
- **Real motion**: punches, kicks, throws and wrestling come from motion capture (or the user filmed on a phone),
  so each fighter moves like a different person. This is half of "the movesets feel different".
- **Cloth**: Blender's cloth sim makes kameez hems, shalwar, dupatta and chadar swing, baked into the frames.
- **Scriptable**: Blender runs headless from Python. Rendering, cropping, atlases and the manifest are a script
  I write and re-run; a frame-data change means re-rendering, not redrawing.
- **Cheap**: everything runs locally on the RTX 4070 Ti SUPER (16 GB). No paid service is needed.

### Pipeline (each step a script in `tools/model_art/`, outputs checked in like the rigs)
1. **Model sheet** (user, Google Flow, ~10 min per fighter): one full-body image per fighter, front view, A-pose,
   flat light, plain background. Plus a back view if Flow gives a matching one. The prompt is generated from
   `tools/rig_art/roster.toml` so the look matches the approved references.
2. **Image to 3D** (local): an open image-to-3D model on the GPU turns the sheet into a textured mesh.
   **Check the licence first**: TRELLIS (Microsoft) is MIT-licensed. Hunyuan3D's licence excludes some regions
   (EU, UK, South Korea), which is a problem for a game on Google Play, so don't use it.
3. **Cleanup and rig** (Blender, scripted): decimate/remesh, a standard humanoid skeleton (Rigify or a Mixamo-
   compatible skeleton, auto weights), separate cloth meshes for hems and scarves. The face may need a hand fix:
   at sprite size (~300 px tall on a phone) small mesh flaws disappear, faces don't.
4. **Motion**: a library of ~25 clips per fighter (list below). Sources, in order:
   - Mixamo: free, royalty-free in commercial games, needs an Adobe login (the user downloads the FBX files
     I list by name). Has boxing, kicks, karate, capoeira, wrestling.
   - The user (or family) filmed on a phone doing the signature moves, turned into motion locally with a video-to-
     motion model (e.g. GVHMR/WHAM-class tools; licence check at the time). Fun, original, and nobody else's.
   - Hand-keyed fixes in Blender for timing (the active frame must land on the frame data, see step 6).
5. **Toon render** (Blender, headless): orthographic side camera, cel shader with 2–3 tones, inverted-hull ink
   outline, transparent background, rendered at 2× and downscaled (same `scale` rule as the old sprites).
6. **Retime to frame data**: each attack clip is cut into startup / active / recovery and resampled so the hit pose
   lands on the first active frame. This is the rig plan's rule ("poses keyed to startup/active/recovery") applied
   at render time. Frame data stays the source of truth: change the JSON, re-render.
7. **Into Godot**: atlases and a manifest in the format `godot/scripts/view/sprite_set.gd` already reads (the
   version 3 sprite path). Use VRAM-compressed textures (ETC2/ASTC). Budget ~300 frames per fighter; only the two
   fighters in a match are loaded.

The open question the pilot answers is quality: does image-to-3D give a fighter that reads as *our* character with
Pakistani clothes, after a toon render? If it doesn't, don't go further down this route.

### Pilot first (1–2 sessions), then decide
Hamza only: model, rig, 6 clips (idle, walk, jab, kick, hit, knockdown), toon render, in-game. Output: a side-by-side
screenshot of old rig vs new sprites on the phone resolution, and an APK to play. **The user decides go / no-go.**

### Fallbacks if the pilot fails
- **B. Real-time 3D in Godot** (same models, toon shader, no pre-render): only if the models are good but the
  sprite memory or render quality is the problem. The Galaxy A16 can draw two low-poly toon characters.
- **C. Frame-by-frame drawings with a locked pipeline**: AI pose images per key frame (3–5 per move, held, like
  classic fighting games), then palette-locking to the fighter's colours and re-inking so frames match. More user
  time in Flow, more drift.
- **D. Commission an artist** for one fighter's sprites to set the style. Costs money; listed for completeness.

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
1. **Fighter briefs** (this session's table → one page per fighter: fantasy, signature, combo, specials, super,
   clip list). User reviews. No code.
2. **Art pilot** (Hamza, see above). User decides.
3. **Sim features** for the new movesets, tested on the current rigs (art-independent, so it can overlap with 2).
4. **Per fighter**: new JSON → model → clips → render → measure → CPU tuning. One to two sessions each.
5. Then the old Phase 2 leftovers (voice grunts, endings) and Phase 3.

Rough cost: 10–14 sessions, most of it step 4. The release plan's Phase 2 items reopen for all six.

### Clip list per fighter (~25)
idle, walk forward/back, crouch, jump (up, forward, back), dash/run, block high/low, hit high/low, knockdown + get
up, throw + thrown, auto combo steps (3–5), 4 specials, super, intro, win, lose. Projectiles and effects stay
in-engine as now.

## What the user does
- Generate one model-sheet image per fighter in Flow (prompt from the roster) — for the pilot, only Hamza.
- Download the Mixamo clips on the list (Adobe login), or film the signature moves.
- Judge the pilot and each fighter. React to the identity table above.
