# Weapons (Phase 2R, decided 2026-12-10)

After the 3D no-go the user chose to give the fighters **weapons**: punches are short and read as "cut and
pasted", while a held weapon is the one thing a cutout rig draws perfectly (it's rigid), it gives reach, and a swing
leaves a smear that hides the stiffness. Fighting is mostly with the weapon; punches and kicks stay, but play a
smaller part. Hamza is built (below); the other five are proposals for the user to react to.

## The cast

| Fighter | Weapon | Why it's theirs | How it plays | Art |
|---|---|---|---|---|
| **Hamza** (Lahore) | **Baans**: the kite-catcher's bamboo pole, thorny twigs tied at the tip to snag cut kites at Basant | The rooftop kite runner already chases kites with one | Long two-handed pokes, an overhead slam, a low sweep; the charkhi string now flies from the pole's tip. Still a rushdown (runs in, pole keeps you at the end of it) | **Built**: painted by `extras.py` (bamboo), held in his own drawn hands |
| **Bashir Pehlwan** (Gujranwala akhara) | **Mugdar**: the wrestler's wooden training club (already on his back in his art) | Every akhara has them; he trains with them daily | Short, very heavy one-handed swings with armour; the other hand still grabs. Slowest, biggest hits | Club from his parts sheet (or painted) |
| **Ali Changezi** (Quetta) | **None by choice**: wrapped fists | The calm sensei who doesn't need one; one unarmed fighter makes everyone else's reach readable | His reach is the Kiai Wave; punches stay | Nothing new |
| **Sana** (Karachi) | **Tape-ball cricket bat** | Karachi street cricket, the city's other religion | Her kicks stay the signature (air game); the bat gives her one big ground swing and a launcher ("sixer") | Bat painted by `extras.py` (simple shape) |
| **Palwasha** (Peshawar) | **Squash racquet** (already in) | She's the squash champion | Unchanged: the racquet is her reach, the ball her projectile | Done |
| **Mahnaz** (Gwadar) | **Boat oar**, painted like the Gwadar fishing boats | The sea fighter's tool; sweeping and calm | Wide flat sweeps that push you away; parry with the oar's blade; the counter is an oar swing | Oar painted by `extras.py` |

Questions for the user: Ali unarmed or not? Sana's bat (or a motorbike chain / helmet)? Mahnaz's oar (or a fishing
spear)?

**2026-12-14:** weapons are separate from the fighters now: one picture and one JSON each, and any rig can hold any of
them (`pose_gallery.gd --rig=bashir --weapon=pole`). Pictures for all five are in `V2_PROMPTS.md`; Ali stays unarmed
unless the user says otherwise.

## What each fighter needs (the Hamza recipe)
1. **`tools/rig_art/weapons.toml`**: the weapon (sizes, grip, how it's held, its prompt). `python
   tools/rig_art/weapon.py <weapon>` writes `godot/assets/weapons/<weapon>.png` + `.json`; `"weapon": "<weapon>"` in
   `godot/data/characters/<id>.json` puts it in the rig's own near hand. (Separately drawn hands were tried and rejected: the user
   hated them. Use the fighter's own hands.)
2. **Poses** in `godot/data/poses/<id>.json`: how the weapon is held everywhere comes from its `hold` (`pole_aim`, `far_grip`) in
   `weapons.toml`; write the stance, block and attack poses (`pole_aim` = degrees above horizontal-forward,
   `far_grip` = where the second hand holds it; leave `far_grip` out of `hold` for a one-handed weapon).
   `"follow"` in an attack entry adds a follow-through pose.
3. **Moves**: weapon normals get the `weapon` property (the weapon can be hit while it's out, so long pokes are
   whiff-punishable) and hitboxes that end where the weapon ends: `hitbox_check.gd` prints "prop reaches N past the
   box", and `props.strike` names the weapon part (per button or per `attack:<move id>`).
4. Tests, soak, frame audit, `scripts/balance.sh`, and a look in game (the swing smear comes for free).

## Hamza numbers (2026-12-10)
Pole: 63 world px in front of the grip (numbers below were measured with the old hand grip; re-check with hitbox_check after any grip change). Poke 78 px box (startup 5), Thrust 92 (9), Patang Hammer 80 (15, overhead),
Gutter Poke 80 (5, low), Gutter Sweep 86 (11, low, knockdown). CPU vs CPU win rate 29 % (28 % before the pole: he was
already the weakest, which the moveset redesign in `docs/briefs/hamza.md` has to fix; not retuned blind).
