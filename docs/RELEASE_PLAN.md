# Release plan: free version 1.0 on Google Play and itch.io

Every session starts with the newest progress-log entry (bottom), works on the first open item of the current
phase, and ticks boxes when done. Change the plan on purpose (write down why), not by drifting. The full plan up to
2026-12-18, with every finished phase and the whole log, is in
[archive/RELEASE_PLAN_until_2026-12-18.md](archive/RELEASE_PLAN_until_2026-12-18.md).

## The goal
A **free, finished, polished** fighting game with **6 fighters** (Hamza, Bashir, Ali, Sana, Palwasha, Mahnaz) on
**Google Play** and **itch.io** (Windows, Linux, APK). "Finished" = a stranger installs it, understands it, plays a
story and versus matches, and nothing looks like a prototype.

## Who it's for
**Casual players blowing off steam**, not the fighting-game community: someone on a bus picks it up, mashes a bit,
feels strong and wins.
- Easy controls everywhere: stick + ATTACK, SPECIAL, SUPER. ATTACK repeated = automatic combo.
- Adrenaline: big fighters, heavy hit-freeze, Roman-Urdu praise and taunts, super cinematics.
- Winning feels good: the CPU eases off when the player keeps losing; unlimited continues.
- **No ads, no purchases, no grind. Ever.** Everything unlocks by playing.
- Taunts stay playful and family-friendly, never about province, ethnicity or language.

## Decisions
| Decision | Choice |
|---|---|
| Stores | Google Play + itch.io (Steam maybe later) |
| Price | Free, no ads, no in-app purchases |
| Online play | Not in 1.0 (the sim is rollback-ready; 1.1) |
| Modes | Fight (CPU), Story, 2 Players (also on one phone), Practice, a guided first fight, Stickers, Options |
| Input | Simple controls on every platform |
| Language | English UI; praise and taunts in Roman Urdu |
| Art | Cutout rigs, v2 designs, held weapons (see `docs/ART.md`) |

## Done so far
Phase 0 (export skeleton, 60 fps on the phone), Phase 1 (sound, music, effects, frame-data targets), Phase 1.5
(casual pivot: simple controls, adaptive CPU, praise and taunts), Phase 2 (all six playable with their own
movesets), Phase V2 (the six redrawn, weapons apart, new art chosen 2026-12-15), Phase D (demo 0.1.0 on itch.io,
public since 2026-12-17), menus, story mode, practice, tutorial, options, pause move list, save file, 7 stages,
recorded music, app icon, release keystore.

## Phase T: everybody gets a turn (0.3.0, from the 2026-12-24 play test)
- [x] First minute: FIGHT button, guided first fight instead of the tutorial, saved stories, a sticker after every fight.
- [x] Fight: JAWAB, knocked apart, safe get-up, a CPU that comes to you, 60-second rounds, a camera of one size.
- [x] Every normal on a button (second combos, dash attack); own poses and hit reactions for all six.
- [x] Two players on one phone (rough version).
- [ ] **Checkpoint:** the user plays 0.3.0 on the phone. Keep, change or drop each part.

## Now: Phase A, smoother animation (before Google Play)
All view-side: the sim, frame data and balance don't change. Run the tests, soak and `hitbox_check` after every
step. Hamza first, then the others. Done: motion lab, far-arm fix, PoseBlender, 3D-skeleton pilot (stay 2D),
1 curves through key poses, 2 overlap, 3 strikes accelerate into the hit (details: `docs/ART.md`, numbers: TESTING.md).
- [ ] **Checkpoint:** the user watches Hamza on the phone. If steps 1–3 don't visibly help, stop and rethink.
- [x] 4. Feet stay put while walking (computed steps, 2026-12-24): slide 3-5 -> 1-2 px a frame.
- [ ] 5. Weight and lean: pelvis dip and chest lean into strikes, lean on dash and on hit, walk bob.
- [x] 6. Hit reactions by height and strength (2026-12-24).
- [ ] Far hand in two-handed backswings (the IK spins the forearm when the arm folds; let the hand let go smoothly).
- [ ] Visual review by the user: every move of every fighter, frame by frame, from review sheets; fix, repeat.
- [ ] Roll out to Bashir, Ali, Sana, Palwasha, Mahnaz, Jalal and Pahar.
- [ ] Re-shoot store screenshots, the trailer and the itch GIF.
- **Exit:** the user says the motion is clearly smoother on the phone; tests, soak, audit, `hitbox_check` pass.

## Ideas from the v4 APK (a collaborator's patched 0.1.0, read 2026-12-18)
Ported (view-side): closer camera (zoom 3.0, feet always on screen), impact glow with bolts, swing smears for fists
and feet. Each of these is its own change:
- [x] Closer start positions (440/760, 2026-12-24).
- [ ] Smaller textures: his APK was 52 MB, ours 85 MB with the same pictures. Check import compression before Phase 6.
- [ ] Spinning heavy kick (sideways squash during startup). Try on one fighter, show the user.
- [ ] Air kick pose (`air_kick_startup`/`air_kick_active`) for jump kicks.
- [ ] ADVANCED controls option (4 attack buttons, direction + button normals, Hamza's extra normals). After 1.0
      unless the owner says otherwise; needs its own tests and a balance pass.
- [ ] Two quick hits' damage numbers overlap ("8" and "4" read as "84"): offset them.
- Not taken as they were: step-in for everyone and against a reeling fighter, a minimum step-in, Ali's halved
  hitboxes, lower jumps. Each can come back as a measured PR.

## Phase 6: Store release
- [ ] Android App Bundle (`.aab`) signed with the release key, the target API level Google requires.
- [ ] Google Play: listing, screenshots, content rating, data safety ("no data collected"), privacy policy page.
      **Closed test with 12+ testers for 14 days** (required for new personal accounts), then production.
- [ ] itch.io: update the page and builds with `butler` (versioned channels).
- [ ] Credits screen (tools, sound licences, testers).
- **Exit:** live on both stores.

## Still open from earlier phases
- [ ] Read the itch.io comments and the testers' notes; fix the top three complaints.
- [ ] Portraits and endings to match the new art.
- [ ] Voice grunts (shared by gender).
- [ ] Balance: all 36 matchups within 40–60 %, no dominant move; HARD/BRUTAL beat a masher, EASY/BEGINNER lose to one.
- [ ] Human playtests (10+ people, phone and PC, some in Pakistan); a cultural read of names, clothes and endings.
- [ ] Performance on the weakest phone we can get.
- [ ] Stages: parallax layers and light animation (kites, crowd, waves).
- [ ] HUD final art, game logo; Windows .exe icon (needs rcedit); kameez hems in kicks; Hamza's spool.
- Later, if the movesets need them: command grab, hold-to-charge, air specials, run, wall/ground bounce.

## Risks
- Scope creep: no 7th playable fighter, no online in 1.0. Ideas go to "After 1.0".
- Phone performance and touch controls: test on real phones along the way, not at the end.
- Play's 14-day closed test: start it as soon as there's a stable build.

## After 1.0
Rollback online play (1.1) · Steam · the other 10 roster fighters as free updates · Urdu UI · ADVANCED controls ·
bending meshes at the joints and mocap-based poses.

## Progress log (newest first; older entries in the archive)
- 2026-12-26: 0.3.3, **all six turn** (owner: "Yes, all five"). Same tool; shirt fronts are mirrored across their buttons
  or zip, two-handed grips turn with the near arm. View only. **Next:** the owner's verdict from the phone.
- 2026-12-26: 0.3.2, **Ali's body turns** (owner: "Yes, try Ali"). No new paintings needed: his chest painting is wrapped
  around a rounded torso and turned in 15 steps (`tools/rig_art/turn_chest.py`, ART.md). Chest open in guard, coils
  on the wind-up, back showing in the punch; punches reach their hitboxes better. View only.
  **Next:** the owner's verdict on Ali; if yes, the other five the same way.
- 2026-12-26: 0.3.1, **two real arms** (user: Ali looks one-armed, proportions off). Both arms hung from the same spot
  behind the chest; the paintings show the far one at the chest's front. Moved it there, the shoulders turn with the
  arms, short arms and big heads corrected at load time (`FighterRig.FIT`), Ali has a two-fisted guard. View only.
  **Next:** the owner's verdict; if a real body turn is still missed, new chest pictures from two more angles.
- 2026-12-24: **0.3.0, "everybody gets a turn"**, after the first real play test (people stuck in the tutorial; whoever
  started a combo finished the fight; moves felt repetitive; the camera zoomed out on jumps). Phase T above lists what
  was built; rules in `docs/GAME_RULES.md`. A mashing robot against MEDIUM: longest beating 60 % -> 38 % of a health
  bar, the fight changes hands 9 times a round instead of 5, 8 different moves instead of 6. Rounds are still short
  for a masher (about 13 s). The new combos moved the balance (Mahnaz 72 %, Sana 38 %); retuned to 44-58 % (TESTING.md).
  **Next:** the owner plays it on the phone and says what to keep.
- 2026-12-18: Docs made lean: CLAUDE.md rewritten short; game rules, art and audio notes moved to
  `docs/GAME_RULES.md` and `docs/ART.md`; finished phases and the old log archived; machine-specific notes moved to
  a git-ignored `CLAUDE.local.md`.
- 2026-12-18: A friend sent a modified 0.1.0 APK ("v4 fighter feel"); he becomes a collaborator (the owner makes
  the repo private and invites him). New `CONTRIBUTING.md`. Ported the closer camera, impact glow and limb swing
  smears (view-side, 164 tests pass). **Next:** the Phase A phone checkpoint (now with the closer camera too), or
  step 4 (foot locking).
- 2026-12-17: Phase A step 2 done (overlap, `PoseOverlap`). 164 tests, soak, audit pass; hitbox check unchanged.
  If the trail is too subtle on the phone, raise `PoseOverlap.LAG`.
- 2026-12-17: itch.io page is public. Feedback starts now: log the top complaints here.
- 2026-12-16: Phase A started: motion lab, far-arm fix, PoseBlender, 3D pilot (stay 2D), steps 1 and 3. Hamza's
  CPU-match snaps 20 -> 4, jerk halved; every fighter better.
