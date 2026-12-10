# Weapons (Phase 2R, decided 2026-12-10)

After the 3D no-go the user chose to give the fighters **weapons**: punches are short and read as "cut and
pasted", while a held weapon is the one thing a cutout rig draws perfectly (it's rigid), it gives reach, and a swing
leaves a smear that hides the stiffness. Fighting is mostly with the weapon; punches and kicks stay, but play a
smaller part. Hamza is built (below); the other five are proposals for the user to react to.

## The cast

| Fighter | Weapon | Why it's theirs | How it plays | Art |
|---|---|---|---|---|
| **Hamza** (Lahore) | **Baans**: the kite-catcher's bamboo pole, thorny twigs tied at the tip to snag cut kites at Basant | The rooftop kite runner already chases kites with one | Long two-handed pokes, an overhead slam, a low sweep; the charkhi string now flies from the pole's tip. Still a rushdown (runs in, pole keeps you at the end of it) | **Built**: painted by `extras.py` (bamboo), hands from `hands.jpg` |
| **Bashir Pehlwan** (Gujranwala akhara) | **Mugdar**: the wrestler's wooden training club (already on his back in his art) | Every akhara has them; he trains with them daily | Short, very heavy one-handed swings with armour; the other hand still grabs. Slowest, biggest hits | Club from his parts sheet; needs a grip-hand sheet |
| **Ali Changezi** (Quetta) | **None by choice**: wrapped fists | The calm sensei who doesn't need one; one unarmed fighter makes everyone else's reach readable | Fist skins (fist / palm hands sheet) make his punches look like punches; his reach is the Kiai Wave | Needs a hands sheet like Hamza's |
| **Sana** (Karachi) | **Tape-ball cricket bat** | Karachi street cricket, the city's other religion | Her kicks stay the signature (air game); the bat gives her one big ground swing and a launcher ("sixer") | Bat painted by `extras.py` (simple shape) + grip hands |
| **Palwasha** (Peshawar) | **Squash racquet** (already in) | She's the squash champion | Unchanged: the racquet is her reach, the ball her projectile | Done |
| **Mahnaz** (Gwadar) | **Boat oar**, painted like the Gwadar fishing boats | The sea fighter's tool; sweeping and calm | Wide flat sweeps that push you away; parry with the oar's blade; the counter is an oar swing | Oar painted by `extras.py` + grip hands |

Questions for the user: Ali unarmed or not? Sana's bat (or a motorbike chain / helmet)? Mahnaz's oar (or a fishing
spear)?

## What each fighter needs (the Hamza recipe)
1. **Hands sheet** from Flow (one image): the prompt is in the 2026-12-10 session (fist side, fist front, open palm
   forward, hand gripping a thin stick; same character, magenta background). Save as
   `tools/rig_art/rig_raw/<id>/hands.jpg`.
2. **`tools/rig_art/rigs/<id>/extras.json`**: hand pieces (wrist point, tip point, and for the grip hand the stick's
   axis and where to erase it) and the weapon (`kind`, length in front of / behind the grip, width, colour).
   `python tools/rig_art/extras.py <id>` (build_rig.py runs it too) writes the parts and adds `skins` and the weapon
   bone to `rig.json`.
3. **Poses** in `godot/data/poses/<id>.json`: `"defaults": {"pole_aim": .., "far_grip": ..}` for how the weapon is
   held everywhere, then the stance, block and attack poses (`pole_aim` = degrees above horizontal-forward,
   `far_grip` = where the second hand holds it; leave `far_grip` out of `defaults` for a one-handed weapon).
   `"follow"` in an attack entry adds a follow-through pose.
4. **Moves**: weapon normals get the `weapon` property (the weapon can be hit while it's out, so long pokes are
   whiff-punishable) and hitboxes that end where the weapon ends: `hitbox_check.gd` prints "prop reaches N past the
   box", and `props.strike` names the weapon part (per button or per `attack:<move id>`).
5. Tests, soak, frame audit, `scripts/balance.sh`, and a look in game (the swing smear comes for free).

## Hamza numbers (2026-12-10)
Pole: 63 world px in front of the grip. Poke 78 px box (startup 5), Thrust 92 (9), Patang Hammer 80 (15, overhead),
Gutter Poke 80 (5, low), Gutter Sweep 86 (11, low, knockdown). CPU vs CPU win rate 29 % (28 % before the pole: he was
already the weakest, which the moveset redesign in `docs/briefs/hamza.md` has to fix; not retuned blind).
