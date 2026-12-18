# Release plan: free version 1.0 on Android (Google Play) and PC (itch.io)

Agreed 2026-12-07. **This is the plan we follow.** Every session starts here, works on the first unchecked item of the
current phase, and ticks boxes when they're done. Change the plan on purpose (write down why), not by drifting.

## The goal
A **free, finished, polished** fighting game with **6 fighters**, released on **Google Play** (Android) and **itch.io** (Windows + Linux, plus the Android APK).
"Finished" means a stranger can install it, understand it, play a full arcade run and versus matches, and nothing
looks or feels like a prototype.

## Who it's for (decided 2026-12-08, overrides anything below that disagrees)
**Casual players blowing off steam**, not the fighting-game community. Someone on a bus or after a hard day picks it
up, mashes a bit, feels strong and wins. The user's daughter is a target player. Rules that follow from this:
- **Easy controls everywhere, PC too:** stick + 3 buttons (ATTACK, SPECIAL, SUPER). No motion inputs, no
  "classic" mode. ATTACK repeated = automatic combo; SPECIAL + direction picks the special; SUPER glows when ready.
- **Adrenaline:** big fighters (camera zoom), heavy hit-freeze, Roman-Urdu praise and taunts on screen
  (*Shabash! Zabardast!*), super cinematics, every fighter visibly different (own colours, sparks, trails).
- **Winning feels good:** the CPU quietly eases off after the player loses twice, free unlimited continues.
- **No ads, no purchases, no grind. Ever.** Everything unlocks by playing. Say so on the store page.
- Taunts stay playful and family-friendly, and never about province, ethnicity or language: each fighter
  represents a province, so a jab there reads as an ethnic insult.
- If it bombs, it bombs: we make the game we'd enjoy.

The other 10 fighters stay in the repo (art, rigs, roster) and come later as free updates. They are **not** in the
release build's select screen.

## Decisions

| Decision | Choice | Why |
|---|---|---|
| Launch roster | **Hamza, Bashir, Ali, Sana, Palwasha, Mahnaz** | 3 men, 3 women, all 4 provinces, 6 different archetypes (below). Hamza/Bashir/Ali already play. |
| Price | Free, no ads, no in-app purchases in 1.0 | Ads and IAP bring SDKs, privacy forms and data rules. Free and clean is the fastest way to ship. |
| PC store | **itch.io** (decided 2026-12-07; Steam dropped) | Free to publish, no fee, upload with `butler`. "Pay what you want" lets players donate. Steam stays possible later. |
| Online play | **Not in 1.0.** Local versus only (players can still use Parsec themselves) | Rollback netcode is a big job. The sim is already rollback-ready (tested), so it's version 1.1. |
| Modes | **Story** (per fighter: ~5 fights with in-engine dialogue scenes, then the 4-image ending; replaces arcade), Versus (CPU / 2 players), Practice (free play vs a dummy + a 1-minute tutorial), Options | Decided 2026-12-08. Story = arcade plus talking, so it's one feature, not two. Training mode with frame data was cut: casual players don't need it. |
| Stages | 3 (Lahore rooftop at Basant, Karachi/Lyari street, Gwadar coast) | Enough variety; each is one image plus a few animated layers. |
| Engine/version | Godot 4.7.2, keep the deterministic sim rules in CLAUDE.md | No change. |
| Input | Simple controls only, on every platform (2026-12-08): stick + ATTACK / SPECIAL / SUPER | Casual audience; quarter circles on glass don't work. |
| Languages | English UI; praise words and taunts in **Roman Urdu** (2026-12-08). Urdu script later | Roman Urdu reads in a split second mid-fight and needs no Nastaliq font work. |

### The six
| Fighter | Province, setting | Archetype | Moveset status |
|---|---|---|---|
| Hamza | Punjab, urban | rushdown, air dash, charkhi tether projectile | borrows `shadow` → needs `hamza.json` |
| Bashir Pehlwan | Punjab, rural | armored kushti grappler | borrows `titan` → `bashir.json` (fix weak corner combos) |
| Ali Changezi | Balochistan, urban | balanced karateka (fireball, uppercut) | borrows `ryokan` → `ali.json` |
| Sana | Sindh, urban | taekwondo, air game, slides under highs | new |
| Palwasha | KP, urban | squash racquet zoner, ball ricochets off the wall | new (racquet prop angles) |
| Mahnaz | Balochistan, urban | counter-fighter with a **parry** | new (parry = new sim mechanic) |

Swaps are fine if a fighter's art turns out bad, but decide before Phase 2 starts for that fighter.

## Phases
Each phase has an **exit test**. We don't start the next phase until the exit test passes (small overlap is fine).
Estimates are in working sessions like the ones so far, not calendar dates.

### Phase 0: Shipping skeleton (1–2 sessions)
Prove the whole path to a phone and a PC works *before* building content on top of it.
- [x] Install Godot export templates (4.7.2) and the Android SDK/JDK; create a debug keystore.
- [x] Android debug build runs on the user's phone; measure fps in a CPU vs CPU match. (Galaxy A16, Helio G99:
  60.0 fps, worst frame 16.7 ms over a minute of fighting.)
- [x] Windows and Linux builds export; the Linux build runs a full CPU match. (Windows build not run yet: no Windows PC here.)
- [x] A build script (`scripts/build_all.sh`) produces all three builds; version number in one place.
- [x] Release-only roster filter: the select screen shows only the six (`data/roster.json`, `--all-fighters` for all).
- **Exit:** the current game is installed and playable on a real Android phone at a steady 60 fps.

### Phase 1: Game feel and sound (2–3 sessions)
Make the 3 existing fighters *feel* good. This is the make-or-break of any fighting game, and every later fighter
inherits it.
- [x] Audio system in the view (reads `FighterSim.events`, never touches the sim): hit, block, whiff, KO, jump,
      land, menu sounds (`SoundDirector`). Round calls are dhol phrases and a gong until an announcer is recorded.
- [x] Music: menu theme + one track per stage (dhol/tabla-led). Synthesized placeholders from
      `tools/audio/make_audio.py`; the user judges them by ear and may replace them.
- [x] Hit sparks, block sparks, screen shake tuned per hit strength (3 tiers shared with the sounds); KO slow
      motion + flash. Hitstop is frame data, tuned per fighter in Phase 2.
- [x] Settle known issue 1 in `docs/TESTING.md` (every normal punishable): frame-data philosophy below. Applied
      per fighter in Phase 2 when each gets its own JSON (the borrowed movesets aren't retuned).
- [x] Fix the F1 overlay's advantage numbers (known issue 2): `AdvantageMeter` measures live, tested equal to FrameLab.

#### Frame-data philosophy (targets, *measured* by `tools/frame_audit.gd`, not the JSON formula)
Fastest normal in the game: 3–4 frames. A move is "safe" if the defender's fastest move can't punish it.

| Kind | On block | On hit | Notes |
|---|---|---|---|
| Light normals (jabs, short kicks) | −1 to +1 | +3 to +5 | links into lights; jab pressure is real but short |
| Medium normals | −2 to −3 | +2 to +4 | safe against jabs, chain into specials |
| Heavy normals | −4 to −7 | 0 to +3 | punishable up close, safe-ish at max range (pushback) |
| Sweeps (knockdown) | −8 to −12 | knockdown | a clear punish on block |
| Projectiles | + at range, punishable point-blank | | zoners need a full screen to be safe |
| Reversals (uppercut/DP) | −15 or worse | knockdown | the risk is the point |
| Command grabs / throws | unblockable | knockdown | slow startup or short range to compensate |
| Overheads | −3 to −6 | +1 to +3 | slower than lows (12+ frames) so they can be reacted to |

Each fighter can break one row on purpose as their identity (e.g. Sana's slide is safe), written in their JSON's
notes. Tuning tip: one more frame of blockstun or hitstun = one frame more advantage, almost exactly.
- **Exit:** a 2-player session with someone who hasn't played it; they say hits feel solid.

### Phase 1.5: Casual pivot (added 2026-12-08, before Mahnaz)
Mahnaz is designed for these controls, so this comes first.
- [x] Simple controls in the sim (deterministic, tested, rollback-safe): ATTACK auto-combo per fighter, SPECIAL +
      direction picks a special (no motions), SUPER button. Done 2026-12-08 as a per-fighter mode
      (`simple_controls`): players use it, the CPU keeps the classic inputs (same moves, already balanced). The
      auto combos are measured, not guessed (`tests/test_simple_controls.gd` checks every hit connects); the
      soak has a casual "simple" player. Bashir's and Palwasha's combos have no special finisher that connects
      with today's frame data. Double-tap dash and air dash added; players have no overhead (casual players hold forward while mashing, so forward + ATTACK would turn every jab into a slow overhead).
- [x] Touch layout: 3 buttons (big ATTACK, SPECIAL, SUPER that glows when ready); the floating stick's ring stays on
      screen; stretch aspect `expand` (no black bars on wide phones), buttons pinned to the real screen corner.
      Keyboard: arrows + A/S/D (J/K/L); gamepad: X/A, B, Y/RB. (2026-12-08; the user tries it on the phone at the end.)
- [x] Camera: follows the fighters, zooms up to 2.2x when they're close (~40 % of the screen height; more would
      hide too much of the stage), punches in on KO and supers. The world is drawn by a child node
      (`WorldView` in fight/fight_view.gd) whose transform is the camera; the HUD isn't zoomed. **Stages (Phase 4) must be
      painted at 2x resolution (2400x1400)** or they blur at full zoom.
- [x] Adrenaline pass (2026-12-08): specials spark in the fighter's colour, afterimages behind specials/supers/
      dashes, Roman-Urdu praise as the combo climbs (SHABASH / ZABARDAST / KAMAAL / BEMISAAL), PEHLA WAAR, DHAMAKA
      when a super lands, taunt bubbles at round start and on a win, super banner + half-speed start + camera
      punch-in, PERFECT / BAAL BAAL BACHE / KHEL KHATAM. Words: `data/hype.json` (with English meanings) for the
      user and family to review. Not done: a crowd cheer sound (needs a recording or better synthesis).
- [x] Adaptive CPU (2026-12-08): CPU skill is a number that blends difficulty levels (new BEGINNER below EASY);
      `MatchSim.adaptive_cpu` eases it 0.5 after a round the human loses and raises it 0.25 after an easy human
      win; across matches the session remembers it (never above the menu level + 1). Menu default is EASY.
      Measured with `tools/casual_check.gd` (a casual bot that mashes ATTACK): it beats EASY 87 %, MEDIUM 70 %,
      HARD 57 %. Good for winning; **too easy at the top**: in Phase 5 the higher CPU levels must learn to
      block/punish a held ATTACK, or the game becomes "hold A to win".
- **Exit:** the user's daughter (or any non-gamer) picks it up on the phone with no explanation and wins a fight
  with a combo and a super in the first two minutes.

### Phase 2: The six fighters (8–12 sessions, the biggest phase)
One fighter at a time, **fully finished**, in this order: Hamza (template), Ali, Bashir, Sana, Palwasha, Mahnaz.
Per fighter, the "done" checklist:
- [ ] Own `godot/data/characters/<id>.json` matching the roster style (≈ 6 normals, 3–4 specials, 1 super that costs
      meter, a throw).
- [ ] Poses for every move incl. specials and the super; intro, victory and defeat poses.
- [ ] Props and cloth that move (Palwasha's racquet, kurta/kameez hem springs).
- [ ] Sound set (voice grunts can be shared by gender), special-move effects.
- [ ] Frame-data audit passes (no infinites), `hitbox_check` passes, CPU AI uses the specials sensibly.
- [ ] Portrait for the select screen, and a 3–4 image arcade ending.

Fighters done: all six ◐ (one ending painting each is in since 2026-12-11; the redo in Phase 2R reopens them)

Shared work done with Hamza, so the next five are cheaper: special poses by kind (`special_projectile`,
`special_rising`, `special_vanish`, `super`), intro/victory/defeat poses, cloth sway for every cloth bone, rig props
thrown as projectiles (`props` in `data/poses/<rig>.json`), super/teleport sounds and the super screen dim, the CPU
spending meter, `tools/move_shot.gd` for scripted screenshots, and `tests/test_ai_moves.gd`.

New sim features this phase needs (with tests, deterministic): none left.
Done: parry (Mahnaz, 2026-12-08: a stance move with the `parry` property turns a melee/projectile hit into
nothing and starts its `counter` move, a move in the new `extras` list that no input performs; throws beat it;
the CPU parries slow attacks and sometimes stands in the stance under pressure; `tests/test_parry.gd`),
wall-bounce projectile (Palwasha: `bounces`, `back`, rear guard), tether pull (Hamza's charkhi = a projectile with negative knockback, no sim change), supers spending meter
(meter now carries between rounds), zero-damage moves (teleports) never connect.

### Phase V2: the six redrawn, weapons apart (added 2026-12-14, **do this first**)
**Why:** the user played the game and wants the fighters refreshed before anyone else sees it. Phase D (release) is
paused at D5. Same six people, same proportions (no longer limbs: user's decision), but new designs made without the old
pictures, in covered clothes for a Pakistani audience (user, 2026-12-14). Weapons are their own pictures and files, so any fighter can hold any weapon. The old art stays until the new
art has beaten it side by side. How-to: `docs/REDO_PLAN.md`, "Version 2".
- [x] Prompts: `tools/rig_art/prompts/V2_PROMPTS.md` (6 references, 6 parts sheets, 5 weapons).
- [x] Engine: weapons out of the rigs (`godot/assets/weapons/`, `tools/rig_art/weapon.py`), old/new art switch
      (`--art=old|new|both`, FIGHTER ART row in the options once new art exists).
- [x] Round 1, first try (old pictures attached): came back as copies of the old art; not used (`docs/REDO_PLAN.md`).
- [x] Round 1 again, nothing attached: two full families came back; Claude picked the detailed one for all six
      (`rig_raw/v2/<id>/reference.png`).
- [x] User: round 2, the parts sheets.
- [x] Claude: cut, label, pivot, build (14 key poses per fighter checked by eye).
- [x] User: round 3, the five weapon pictures (2026-12-15).
- [x] Test old against new. **2026-12-15: the user picked the new art.** It is the default now (`FighterRig.art`);
      `--art=old` and the options row still show the old rigs.
- [x] Moves for the new weapons (mugdar, bat, oar): 2026-12-15, `docs/WEAPONS.md`.
- [ ] Portraits and endings to match the new art (after the friends' verdict).
- [x] Step-in (user said yes 2026-12-15): a basic attack that falls up to 30 px short steps in during its startup
      (`FighterSim.STEP_IN_MAX`). Only in matches with a player (CPU vs CPU and the balance table are unchanged), the
      CPU gets it too against a player and spaces for it, never against a reeling opponent (that made jab infinites),
      and only when the step reaches (holding ATTACK from afar walked the masher in: it beat HARD 92 %). Masher vs
      HARD 50 % → 54 %.
- [x] Jumping over the opponent (2026-12-15): holding forward in the air slowed the jump (only Hamza always cleared);
      Bashir couldn't clear anyone. Now holding the jump's direction keeps its speed, jumps go at least
      `MIN_JUMP_SPEED`, Bashir jumps a little higher (15 → 16.5). Tested for every pair.
- [x] Three new stages (Gujranwala akhara, Hanna Lake Quetta, Qissa Khwani Peshawar) and six recorded tracks
      (menu, Karachi, Gwadar, akhara, Quetta, Peshawar; Gemini, `docs/PROMPTS_STAGES_MUSIC.md`). Loop points from
      `import_music.py --find`. Spare: `street_brawl` (a second Karachi take, not played).

### Phase D: Basant demo on itch.io (added 2026-12-10; **paused 2026-12-14 at D5 until Phase V2 is done**; Claude drives)
**Why:** five weeks of building, 17 of 47 boxes ticked, nothing in a player's hands. Three art directions in three
weeks. The fights already work (123 tests pass, all six fighters play), so we wrap a game around what exists and
put it out as a free **early demo** on itch.io. The redo (2R) continues afterwards as updates to a game that exists.
**Frozen until the demo is out:** art direction (cutout rigs + weapons), the six, simple controls. No pilots, no
new sim features. Each session ends with tests + soak + audit green and a commit.
**Exit test:** a stranger downloads the demo from itch.io, gets from title screen to an arcade ending without help,
and 5 playtesters have played it.

Session D1: the first impression
- [x] Lahore rooftop stage from Gemini's concept: `tools/stages/import_stage.py` crops it so the roof floor sits on
      `FT.GROUND_Y` and writes a 2400x1400 `godot/assets/stages/lahore_rooftop/`. Default stage now (the procedural
      arena stays selectable). One flat layer: the painting has no separate layers and already has plenty of
      kites, so no parallax or animated kites; revisit if Gemini sends layered art. A dark band behind the HUD keeps
      it readable on the bright painting.
- [x] (bonus) Karachi street (Gemini) and Gwadar coast (ChatGPT) stages the same way; all three paintings get a
      light wash so fighters stand out. `--stage=<id>` picks one for screenshots; Lahore is the default. The
      Karachi and Gwadar music is still the synthesized placeholder.
- [x] Music and announcer. `tools/audio/import_music.py`: Gemini's track = `basant.ogg` (menu + Lahore fights),
      loops 52.30 s -> 23.85 s (16 bars at 135 BPM, `LOOP_OFFSETS` in `sound_director.gd`); the synth menu and
      Lahore tracks were retired. `tools/audio/cut_announcer.py`: 16 clips in `godot/assets/audio/voice/`, named by
      Whisper (`whiteaurat` env has faster-whisper + ffmpeg) and each checked. In game: "Round 1/2", "Final round",
      "Fight", "Knockout", "Perfect" (winner untouched), "You win" (human beats CPU) or the winner's name (2P/CPU vs
      CPU), "Select your fighter". The names and "Versus" wait for the VS screen (D2). Whisper hears "Mahnaz" as
      "Mana's": user to check the pronunciation.
- [x] Title (user's pick, 2026-12-11): **Nok Jhok: Rooftop Fighters** (nok-jhok = friendly squabbling; the
      subtitle tells strangers it's a fighting game). **"Bo Kata!"** (the Basant shout when a kite is cut) is the
      knockout shout: Gemini's two takes (2026-12-11, cut by `cut_announcer.py`) play on every KO, the longer one
      on the KO that wins the match (`SoundDirector.ko_line`). Window title, export names
      and the menu text are renamed. Also considered: Pecha, Basant Brawl, Brawl in Gwalmandi (a stage idea now),
      Acha!. Android package id (user's pick, 2026-12-11): **`com.abubakar.nokjhok`**,
      permanent from the first Play upload.

Session D2: the shell, part 1
- [x] Split `main.gd` (938 lines): `main.gd` (380) = screen flow only; `fight/fight_view.gd` = sim stepping,
      camera, effects, world; `fight/fight_hud.gd` = HUD; `ui/*` = menus as `Control` screens built in code (no
      .tscn: same "plain code" rule as the rest), shared look in `ui/ui_kit.gd` (Noto Sans Condensed Black/Bold +
      Noto Nastaliq Urdu, OFL, in `assets/fonts/`). `--screen=title|menu|select|options|vs` opens one for
      screenshots. `tests/test_shell.gd` walks the whole flow (the runner now waits a frame so nodes get `_ready`).
- [x] Title screen (ChatGPT's Lahore sunset, NOK JHOK + نوک جھوک + ROOFTOP FIGHTERS, "press any key / tap to
      start"), main menu (Arcade, Versus, Practice, Options, Quit on desktop) with a hint line per item. Options =
      CPU level + stage for now (volumes and the save file are D3). Arcade = one CPU fight until the ladder (D3);
      Practice = a partner that gets no input (no health refill: that would need the view to change the sim).
- [x] Character select and VS splash: cards along the bottom, both fighters large above (P1 left, P2 right),
      Versus = P1 then P2 pick, Arcade = the CPU's pick shuffles then locks, back undoes a pick; tap a card to see
      it, tap again or PICK to choose. VS screen: both slide in, "VS" slams, the announcer says name, "versus",
      name; skippable. Portraits: Gemini's six (2026-12-11, drawn from the rigs) via
      `tools/ui/import_portraits.py` → `godot/assets/portraits/<id>.jpg`, on the cards and the VS screen; a fighter
      without one shows its animated rig. (A texture first loaded inside `_draw()` draws white: load in `_init`.)

Session D3: the shell, part 2
- [x] Arcade ladder (`scripts/view/arcade_run.gd`): pick your fighter, then 5 different CPU opponents in a random
      order on rotating stages; the CPU starts each fight 0.3 tougher (from the CPU LEVEL option, capped one level
      above it), the adaptive CPU still works inside a match. Lose or draw = CONTINUE (free, same fight, 0.4 easier
      each time). Ladder screen between fights (portraits, beaten ones crossed out). Then the ending
      (`ui/ending_screen.gd`): the 4 text panels already in `data/endings/<id>.json`, typed out; the last panel
      shows the fighter's ending painting (`assets/endings/<id>.jpg`), the others the portrait. The six
      paintings (Gemini, 2026-12-11) come in through `tools/ui/import_endings.py` (16:9, 2400 wide, JPEG);
      `--screen=ending --p1=<id> --panel=-1` screenshots the last panel.
- [x] Pause menu: RESUME, MOVE LIST, OPTIONS, CHARACTER SELECT (not in arcade), MAIN MENU. The move list
      (`scripts/view/move_list.gd`) is generated from the character JSON for the simple controls (both players'
      in versus). Options: CPU level, stage, music / effects / announcer volume (per audio bus), touch button
      size; the pause menu has the volume and touch rows. Save file `user://save.json` (`scripts/view/save_data.gd`):
      the options + endings seen, written on every change. `--save=PATH` uses another file.
      `--screen=ladder|ending|moves` for screenshots. Gotcha: a Control's children draw over its own `_draw()`
      (the ladder draws on a child canvas above its backdrop).

Session D4: first-time player and fairness
- [x] Tutorial on first launch (`scripts/view/tutorial.gd`, banner in `fight_hud.gd`): Hamza vs a sparring
      partner (Bashir) in a training fight, six steps that tick when the sim shows you did it: walk in, ATTACK
      combo (3 hits), SPECIAL, SPECIAL + direction, block 3 of the partner's punches (it walks in and swings only
      then), SUPER. "NICE!" between steps, "YOU'RE READY!" at the end, then PLAY ARCADE / MAIN MENU. Skippable from
      pause; leaving it any way counts as done (`save.tutorial_done`); TUTORIAL in the main menu replays it. A
      scripted player finishes it in the tests. New sim **training mode** (`MatchSim.training`): no clock, no KO,
      health + meter refill in neutral; Practice uses it too (it had no refill before).
- [x] Balance, measured first with the new `tools/damage_report.gd` (damage per move). Before: Ali 73 %,
      Palwasha 60 %, Mahnaz 56 %, Sana 41 %, Bashir 38 %, Hamza 31 % (24 seeds, 2026-12-11). Found and changed:
      - Bashir's Kushti Charge didn't move (0 damage in 80 matches): new sim property `lunge`; then 14 dmg,
        recovery 26 (it became the masher's best move, so it's punishable on block now).
      - CPU blind spots: Bashir's anti-air picked his 16-frame Akhara Pound (now only launchers ≤ 8 frames);
        after landing a hit the CPU pressed a random button (usually nothing, chains can't repeat a move); it now
        follows its fighter's `auto_combo`, the combo players get from ATTACK.
      - Ali: Chiltan Rising 15 → 11 dmg, startup 3 → 4; Kiai Wave 10 → 9 dmg, recovery 20 → 23; health 100 → 90.
      - Palwasha: Racquet Rise 12 → 11, Boast 8 → 7. Hamza: health 85 → 90, Charkhi 7 → 8, heavy pole strike 11 → 9.
      - Bashir walk 3.6 → 3.9. Sana: health 95 → 100, walk 5.8 → 6.2, ATTACK combo starts with her kick (46 px
        reach, now 9 dmg) instead of the game's shortest jab, Tornado 14 → 15.
      After (48 seeds): Ali 58 %, Palwasha 54 %, Mahnaz 54 %, Hamza 53 %, Bashir 40 %, Sana 40 %. Casual check:
      a masher vs HARD 73 % → 53 % (MEDIUM and below still 90–100 %). Soak, audit (no infinites), 142 tests pass.

Session D5: out the door
- [x] Release keystore (backed up in two places), signed APK, Windows + Linux builds from `scripts/build_all.sh`.
      Done 2026-12-11: package id `com.abubakar.nokjhok`, builds named `nokjhok*`, `scripts/make_release_keystore.sh`
      (user runs it: types the password; key in `~/keys/`, outside the repo), `build_all.sh --release` signs with it
      (tested with a throwaway key: apksigner OK, not debuggable). Key made 2026-12-15 (certificate name Khelo Kudo,
      backed up on the user's Drive). Release builds made by the user the same day.
- [x] itch.io page (user makes the account): screenshots, a GIF, "early demo, free, no ads", AI-content disclosure,
      credits (Gemini art/audio). Upload with `butler`.
      Drafted 2026-12-15: `docs/ITCH_PAGE.md` (form fields, page text, controls, AI disclosure, checklist), 8 shots,
      a GIF and a stand-in cover in `store/itch/` (`scripts/store_shots.sh` remakes them). Account made by the user.
      Icon (Hamza's face) and cover (the six on a rooftop) in 2026-12-15 via `tools/ui/import_icon.py`; page text cut
      short (one-line AI note). Trailer `store/trailer.mp4` and a GIF under 3 MB by
      `scripts/make_trailer.sh`; YouTube text in ITCH_PAGE.md. **Up 2026-12-15** at https://2010ee146.itch.io/nok-jhok, password-protected
      until the user has tested the release APK on the phone; the YouTube trailer is private until then too.
- [ ] 5 playtesters (`docs/TESTERS.md`); fix the top three complaints.

Asset spec for Gemini/ChatGPT requests: portraits 1024x1024, fighter centred, colours from the rig; stage art 16:9,
at least 2400x1400, flat empty floor across the bottom fifth; music loops cleanly, 60–120 s, stereo; voice one line
per file, named by what it says. Raw deliveries go in `inbox/<who>/<date>/`.

**After the demo:** Phase 2R below (briefs, weapons for the other five, per-fighter redo), then Phases 3–6, each
shipped as a demo update. Claude's default answers to the open brief questions are the "I lean to" options written in
each brief; the user can overrule any of them.

### Phase 2R: Art and moveset redo (added 2026-12-08, before Phase 3; plan in `docs/REDO_PLAN.md`)
After playing the Phase 1.5 build the user judged the fighters **cut-and-paste looking** and the **movesets too
similar**. Phase 2's ◐ marks stay as history, but the six are redone. The 3D route (Flow model sheet → TRELLIS →
toon-rendered sprites) was piloted and rejected on 2026-12-10; the cutout rig stays, with a polish pass. Movesets: one signature mechanic per fighter, same direction = same role.
- [ ] Fighter briefs: one page per fighter (signature, auto combo, 4 specials, super, movement, clip list). User reviews.
  Drafted 2026-12-09 in `docs/briefs/` (README = cast overview + new sim features); waiting for the user's review.
- [x] Art pilot: Hamza as a toon-rendered 3D model in game (6 clips) + side-by-side screenshot. **User decides.**
  **No-go** (2026-12-10): cutouts feel more personal. Code removed from the tree (git history keeps it).
- [x] Cutout polish pilot: Hamza with overlapping joints, one silhouette outline, eased/stretchy motion
  (`docs/REDO_PLAN.md`, "Cutout polish pilot") + side-by-side. Grew into **weapons** the same day (user's call):
  Hamza's bamboo pole is in the game (`docs/WEAPONS.md`). The hands sheet was rejected (user hated the hands).
- [ ] Weapons for the other five (`docs/WEAPONS.md`): user answers the open questions, sends a hands sheet per
  fighter; then extras.json, poses, weapon moves, audit, balance.
- [ ] New sim features for the movesets (command grab, hold-to-charge, air specials/air combo, run, wall/ground
      bounce, projectile catch), with tests and the soak.
- [ ] Per fighter (Hamza, Bashir, Ali, Sana, Palwasha, Mahnaz): new JSON, model, clips, render, audit, CPU tuning.
- [ ] Then the Phase 2 leftovers: voice grunts (on hold until the redo), ending images.

### Phase 3: Modes and menus (3–4 sessions)
- [ ] Title screen, main menu, character select with portraits, stage select, VS splash screen.
- [x] Story mode, all six fighters, as a **journey** (user's picture: an old side-scroller, walking screen to screen
      with story text boxes): the fighter walks right through a scrolling stage, text boxes pop up, an opponent
      steps in and a normal 1v1 fight starts on the spot; after the KO the fighter walks on to the next screen.
      ~5 encounters per story, some are "gauntlets" (2–3 weak goons in a row, still 1v1 in the sim), then the
      ending images. Uses the 3 stages (made wider), existing rigs and poses; no multi-enemy brawling, no platforms.
      Opponents: the other five plus some of the 10 non-release roster fighters (already rigged) as one-off
      rivals with a shared generic moveset. Claude drafts the scripts; the user and family review them.
      **Decided 2026-12-15 (`docs/STORY.md`, draft 2):** story mode **replaces the arcade ladder**. One villain
      (Seth Jalal) holds each hero's cause hostage and runs a touring tournament; each story = the other five heroes
      (a shared round-robin, so the stories interweave), then his champion Pahar (saving your friend), then Jalal.
      Dialogue before each fight. Supersedes the side-scroller idea above.
      **Built 2026-12-15:** STORY in the main menu (the arcade ladder is gone from the menu): intro, ladder, dialogue
      before and after each of 7 fights, the ending (panel 1 rewritten for the story), the epilogue once all six are
      done. Text in `godot/data/story/story.json`; Jalal and Pahar rigged (`rigs_v2/`, `story_cast.toml`), Hamza's
      and Bashir's frame data with their own names, weapons (cane, gurz) and a camera-drone projectile; the studio
      stage and its track. Old art left out of the exported builds (still in the repo).
- [ ] Practice: free play vs a dummy, plus a 1-minute first-launch tutorial (move, attack, special, super, block).
- [ ] Options: volume, controls remapping, touch layout size, language placeholder.
- [ ] Pause menu with move list (generated from the character JSON).
- [ ] Save file for settings and unlock state (`user://`).
- **Exit:** a full story run with every fighter, on PC and on the phone, without touching a keyboard on the phone.

### Phase 4: Stages and presentation (2–3 sessions)
- [ ] 3 stages with parallax layers and light animation (kites, crowd, waves); cosmetic only. (2026-12-10: the 3
      paintings are in as flat stages; layers and animation still to do.)
- [ ] HUD final art (health, meter, timer, round markers, names), fonts, game logo.
- [ ] App icon, splash screen. (Icon done 2026-12-15: Android adaptive + legacy, Play 512, window icon; the
      Windows .exe keeps Godot's icon until rcedit is set up.)
- **Exit:** screenshots good enough to put on a store page.

### Phase 5: Playtest and balance (2–3 sessions + waiting time)
- [ ] Balance soak across all 36 matchups; fix anything outside 40–60 % win rate or any dominant move.
- [ ] CPU vs the casual bot (`tools/casual_check.gd`): HARD/BRUTAL should beat a masher; EASY/BEGINNER should lose
      to one. Today a masher beats HARD 57 % (2026-12-08).
- [ ] Human playtests (target: 10+ people, mix of phone and PC, some in Pakistan); short survey.
- [ ] Cultural read of names, clothes and endings by someone from each province.
- [ ] Performance on the weakest phone we can get.
- **Exit:** no "unfair" or "confusing" item repeated by more than one tester is left unfixed.

### Phase A: Smoother animation (added 2026-12-16, **before Google Play**; 3–5 sessions)
Animation is the weakest grade in `docs/REVIEW.md` (D+): fighters stop dead at every key pose, all bones move
together, parts are rigid. Fix it before the Play listing, because store screenshots, trailer and first reviews
would show the old motion. The brief is `fightergame-smooth-animation.md` in the HValyn/Ideas repo (2026-12-15),
checked against the code on 2026-12-16. All of it is view-side: `scripts/sim/` untouched, poses stay a function of
sim state, frame data keeps the timing. Run the tests, soak and `hitbox_check` after **every** step (the art must not
drift from the hitboxes). Work on Hamza first, then roll out to the other five.
- [x] Motion lab tool next to `tools/pose_gallery.gd`: onion-skinned frame strips of a move, per-bone angular
      velocity and jerk curves, planted-foot slide in px, pelvis path, before/after for one seed. (Done 2026-12-16:
      `tools/motion_lab_run.gd`; baseline for all eight rigs in docs/TESTING.md.)
- [x] Far arm on weapon holders (user's observation 2026-12-16: Pahar and some others show one arm and two hands
      in fights). Three causes, all fixed 2026-12-16: (1) the far hand was drawn in front of the weapon but its
      forearm stayed behind the chest (hand with no arm): `FighterRig._order_for` brings the forearm across too;
      (2) the far shoulder sat at the back of the chest, so the far arm crossed the whole torso and came out of the
      belly: while the far hand grips, the shoulder moves 60 % of the way to the chest's front edge
      (`FighterRig.far_shoulder_forward`, measured from each chest picture); (3) Pahar's gurz put the far hand
      only 18 px from the near one, so the far forearm hid behind the near one: `far_grip` 32 (weapons.toml).
      Overhead swings still show mostly one arm (the far arm is behind the head, as in a real side view).
      **User to check on the phone.** Still open: the far elbow's IK flips in swings (Pahar's moves 49 -> 58 pops,
      all far arm); fix with step 4.
- [x] Decide with the user how state changes blend (walk → attack, attack → hit): **view-side memory** (user's
      decision 2026-12-16). The view remembers the last drawn pose per fighter and blends into the new state over a
      few frames. Rules: count sim frames, not render frames (hitstop freezes it, 120 Hz phones blend at the same
      speed); the sim, tests and balance don't change; after a rollback (online, 1.1) the picture may differ for a
      few frames, which is accepted. **Built 2026-12-16** (`scripts/view/pose_blender.gd`, used by the fight view
      and the motion lab; tests in `tests/test_pose_blender.gd`): snaps in moves roughly halved, CPU-match snaps
      halved or better, less jerk for every fighter (table in docs/TESTING.md).
- [x] **3D-skeleton pilot** (added 2026-12-16, user's request): the same 2D parts driven by a 3D skeleton projected
      onto the side view. Torso twist moves the shoulders and hips apart, limbs that swing toward the camera get
      shorter, and depth decides what is drawn in front (the far-arm problems solved for all fighters at once).
      Not the rejected 3D pilot of 2026-12-10: the art stays the same pictures. Pilot on Hamza (guard, walk, low
      kick, super), shown to the user next to today's version. If it wins it replaces step 1; if not, step 1 as
      planned. **Built 2026-12-16; user's verdict: stay 2D** (the pilot stays in the code, off) (`scripts/view/rig_3d.gd`, off unless `--rig3d`;
      Hamza's depth values in `data/poses/depth/hamza.json`). Finding: the parts are side-view pictures, so a chest
      can't turn; twisting about the middle slid the near shoulder off the drawn chest, and turning the arms with
      the chest pulled the hands back (the poses were made for the side view). What works: twist moves only the
      hidden far side, limbs shorten when swung toward the camera, depth decides arm draw order. The visible
      gain is small next to today's rig; a real turn needs parts drawn from more angles or full 3D.
- [x] 1. Spline interpolation (Catmull-Rom/Hermite on bone angles, with angle wrapping) through the key poses
      instead of the two-pose lerp in `rig_poses.gd`. Done 2026-12-16 (`RigPoses.curve`: Hermite, never past an
      authored pose, rests where a value turns or a key repeats; used by every loop and by follow-throughs).
      Measured gain is small: walk keys are stride extremes (the legs turn round there anyway), and the
      blending had already removed the walk's snaps. The big remaining stiffness is the hit frames: a one-frame
      snap into the hit pose, then a dead hold (29 of Hamza's 61 CPU-match dead stops, 18 of his 20 snaps):
      that is step 3.
- [x] 2. Overlap and follow-through: child bones sample the pose curve a little later (forearm → hand → weapon,
      chest → head). Done 2026-12-17 (`scripts/view/pose_overlap.gd`, run by PoseBlender): each trailing bone's
      direction follows its target with a lag, measured against the body (head against the hips, arms and weapon
      against the chest) so a whole-body spin doesn't drag them; 8-18 deg at most; fades out over the strike
      frames so every hit frame is the sim's pose. Not on the far arm of a two-handed grip (IK sets it). Dead
      stops down for every fighter (CPU match: Hamza 45 -> 36, Ali 44 -> 30, Pahar 37 -> 29), jerk a little
      lower; table in docs/TESTING.md. Subtle in still frames: the phone checkpoint decides if it should be stronger
      (`PoseOverlap.LAG`).
- [x] 3. Per-phase easing: anticipation inside startup (never adds frames), snap into active, overshoot and settle
      within recovery (closed-form damped curve). Done 2026-12-16 (`RigPoses._attack_pose`): the wind-up uses the
      first ~70 % of startup, the rest accelerates into the hit (`STRIKE_SHARE`); the hit frames keep moving, 12 %
      past the hit pose or 35 % toward the follow-through (`OVERSHOOT`, `CARRY`); recovery settles from there. The
      first hit frame is still exactly the hit pose (hitbox check unchanged). PoseBlender lets the strike frames
      through (its jump guard had been softening them, so the hit frame still jumped). CPU match, Hamza: snaps
      20 -> 4, dead stops 61 -> 45, jerk 17.8 -> 9.3; every fighter improved (table in docs/TESTING.md).
- [ ] **Checkpoint:** the user watches Hamza on the phone. If steps 1–3 don't visibly help, stop and rethink.
- [ ] 4. Foot locking with the existing two-bone IK; walk-cycle speed from `vel_x` (no skating).
- [ ] 5. Weight and lean from sim state: pelvis dip and chest lean into strikes, lean on dash and on hit, walk bob.
- [ ] 6. Additive hit reactions by height, strength and side, decaying with hitstun (several variants, not one).
- [ ] **Visual review by the user** (added 2026-12-16, user's request): every move of every fighter, frame by
      frame. Claude makes a review sheet per fighter (motion lab strips of each move, numbered frames) and the user
      marks what looks wrong (e.g. Pahar's wind-up frames, "a bit weird"). Fix from the notes, re-sheet, repeat.
      Can run alongside the steps above; do a round after step 3 and again before the store media.
- [ ] Roll out to Bashir, Ali, Sana, Palwasha, Mahnaz (and the story fighters Jalal and Pahar).
- [ ] Re-shoot store screenshots, the trailer and the itch GIF (`scripts/store_shots.sh`, `scripts/make_trailer.sh`).
- **Exit:** the user says the motion is clearly smoother on the phone; tests, soak, audit and `hitbox_check` pass.
- Not in this phase: springy cloth with memory, squash and stretch (brief items 7–8, optional if time allows),
  bending meshes and mocap-based poses (items 9–10): see "After 1.0".

### Ideas from the v4 APK (added 2026-12-18; a friend's modified 0.1.0 build, now a collaborator)
A friend unpacked the 0.1.0 APK, decompiled the scripts and changed the "fighter feel". Read file by file on
2026-12-18 (he worked on 0.1.0, so none of Phase A is in it). Collaborators work in the repo from now on
(`CONTRIBUTING.md`). Ported the same day, view-side only: the closer camera (milder: zoom 3.0, not 3.6; feet always
on screen), the impact glow with bolts on kicks and heavies, swing smears for fists and feet. Still to decide or
measure, each its own change:
- [ ] Closer start positions (his 470/730 vs our 300/900): rounds would open with the fighters big on screen. It's
      a sim change: run the tests, soak, audit and `scripts/balance.sh` before and after.
- [ ] Smaller textures: his APK was 52 MB against our 85 MB with the same pictures (portraits and stages
      recompressed). Look at the import settings (lossy/VRAM compression for the large JPG/PNG backgrounds) before Phase 6.
- [ ] Spinning heavy kick: the fighter squashes sideways during a grounded heavy kick's startup to fake a turn
      (`RigPoses.spin_squash` in his build). Try on one fighter, show the user.
- [ ] Air kick pose (`air_kick_startup`/`air_kick_active` in the shared poses) for jump kicks.
- [ ] ADVANCED controls option (after 1.0 unless the user says otherwise): 4 attack buttons (LP, RP, LK, RK) on
      the touch screen and keys Q/W, direction + button normals (`"commands"` in the character JSON), Hamza's ten
      extra normals (elbow, flick, knee, axe kick, crescent...). Goes against the simple-controls decision as the
      default, fine as an option; needs its own tests and a balance pass.
- Not taken: step-in for everyone and against a reeling fighter (jab infinites, see CLAUDE.md), a minimum
  step-in on every attack, Ali's halved hitbox widths, lower jumps. Each could return as a measured PR.
- Seen while checking: two damage numbers from quick hits overlap ("8" and "4" read as "84"). Offset them.

### Phase 6: Store release (2 sessions + store waiting times)
- [x] Change the Android package name: `com.abubakar.nokjhok` (2026-12-11, D5).
- [ ] Release keystore (backed up in two places), Android App Bundle (`.aab`), target API level Google requires.
- [ ] Google Play: listing, screenshots, content rating questionnaire, data safety form ("no data collected"),
      privacy policy page. **Closed test with 12+ testers for 14 days** (required for new personal developer
      accounts) → production.
- [ ] itch.io: project page (cover image, screenshots, GIFs, trailer), AI-generated-content disclosure, Windows +
      Linux + APK uploads with `butler` (versioned channels), "pay what you want" with $0 minimum. A devlog
      page goes up early (Phase 4) to gather followers.
- [ ] Credits screen (tools, sound licences, testers).
- **Exit:** live on both stores.

**Total: roughly 20–30 sessions.** Phase 2 is half of it. Start Phase 6's slow store steps (accounts, Play closed
test, itch.io devlog page) during Phase 4/5 so the waiting overlaps with work.

## What the user provides (and the alternatives)
| Need | When | What exactly | Alternative if it's hard |
|---|---|---|---|
| An Android phone + USB cable | Phase 0 | Developer options + USB debugging on; ideally a cheap/older phone too | Any phone works for the start; borrow a weak one in Phase 5 |
| Game name | Phase 3 | The title shown everywhere (working idea: "Mela") | Claude proposes a shortlist, user picks |
| Art re-rolls in Google Flow | Phase 2 | Only when a part is unusable; Claude says exactly which prompt | Claude fixes in tools first (see memory: prefer tool fixes) |
| Ending/portrait images | Phase 2 | Generated with prompts Claude writes | Simpler endings: one image + text |
| Sound and music | Phase 1 | Point Claude at sounds you like, or record dhol/voice clips | Claude picks CC0/royalty-free packs and lists licences in credits |
| Announcer voice | Phase 1 | A friend recording ~10 lines in English/Urdu | Free TTS or CC0 voice pack |
| Playtesters | Phase 5 | 10+ people, 12 of them on Android for the Play closed test | University friends, Discord/Facebook gaming groups in Pakistan |
| Cultural readers | Phase 5 | One person per province reads the endings/names | At minimum one Pakistani reader for everything |
| Google Play developer account | Phase 4 | $25 one-time, ID verification | none needed beyond this |
| itch.io account | Phase 4 | Free; tax/payout forms only if donations are switched on | Donations off: no forms at all |
| A web page for the privacy policy | Phase 6 | Any static page (GitHub Pages works) | Claude writes it; user hosts on GitHub Pages |

Accounts, payments and identity forms are the user's to do; Claude can prepare every text and image for them.

## Risks to watch
- **Scope creep**: no 7th playable fighter, no online. (Story mode was pulled into 1.0 by the user, 2026-12-15.) Ideas go to the "After 1.0" list below.
- **Phase 2 art quality**: if a fighter's Flow art can't be fixed in the tools after one re-roll, swap the fighter.
- **Phone performance and touch controls**: tested in Phase 0 and Phase 5, not at the end.
- **Play's 14-day closed test**: start it as soon as there's a stable build.

## After 1.0 (not now)
Rollback online play (1.1) · Steam release (if itch/Play go well) · the other 10 fighters as free updates · Urdu UI ·
simple tournament/lobby features · golden replay tests and visual baselines · bending meshes at elbows, knees and
waist (skinned `draw_polygon`) and more per-move poses from mocap (Ideas repo, `smooth-animation.md`).

## Progress log
- 2026-12-18: A friend sent a modified 0.1.0 APK ("v4 fighter feel"). Read it; he becomes a collaborator
  (repo going private, invite by the user). New `CONTRIBUTING.md` for him and his Claude. Ported the closer camera,
  impact glow and limb swing smears (view-side, 164 tests pass); the rest is listed under "Ideas from the v4 APK".
  **Next:** unchanged (the Phase A phone checkpoint, now with the closer camera too, or step 4).
- 2026-12-17: **Phase A step 2 done** (overlap: head, forearms, hands and weapon trail by a few degrees,
  `PoseOverlap`). 164 Godot tests, soak, audit pass; hitbox check unchanged. **Next:** the checkpoint (the user
  watches Hamza on the phone: `scripts/build_all.sh`, then adb install; the user said the phone check comes
  later), or step 4 (foot locking) before it. If the trail is too subtle on the phone, raise `PoseOverlap.LAG`.
- 2026-12-17: **itch.io page is Public** (user); release announcement drafted for the itch.io forum. Feedback
  starts now: read the comments before the Phase A checkpoint and log the top complaints here.
- 2026-12-16: **Phase A started.** Motion lab built (`tools/motion_lab_run.gd`, docs/TESTING.md has the baseline
  table): feet skate through every walk, crouch-based moves snap in and out, the far arm's IK elbow flips in
  overhead swings. Fixed "one arm, two hands" on two-handed weapons (draw order, far shoulder forward, wider
  gurz grip). User chose view-side memory for state changes; built the same day (PoseBlender). Two-handed
  far arms: when the weapon swings back over the head the far grip comes within 30-40 px of the shoulder and the
  IK spins the forearm; plan: let the far hand let go smoothly when the arm folds that far (show the user).
  Later the same day: user chose to stay 2D after the 3D-skeleton pilot; step 1 (curves through keys) done,
  then step 3 (strike accelerates into the hit, hit frames keep moving, recovery settles): Hamza's CPU-match
  snaps 20 -> 4 and jerk halved, every fighter better. Nothing checked on the phone yet.
  **Next:** step 2 (overlap: hand and weapon trail the arm, head trails the chest), then the checkpoint: the user
  watches Hamza on the phone (`scripts/build_all.sh`, then adb install). Still open: the far hand in two-handed
  backswings, the walk's skating feet (step 4), a first review sheet for the user.
- 2026-12-16 (still paused): **Phase A (smoother animation) added before Google Play** (user's decision), from the
  Ideas repo brief. New order when we come back: itch.io feedback and the top three complaints → Phase A → Phase 6.
- 2026-12-15, **project paused** (user's decision; back in a few months). Version 0.1.0 is on itch.io
  (https://2010ee146.itch.io/nok-jhok, password for now; the user makes it and the YouTube trailer public after a
  phone test). Release key: CN Khelo Kudo, in ~/keys and on the user's Drive. Everything (builds, store images,
  trailer, game assets, source pictures) is packed in `build/nokjhok_complete_2026-12-15.zip`. GitHub repo going
  private (watch Actions minutes: the nightly soak). **When we come back:** read the itch.io comments and the
  testers' notes, fix the top three complaints, then Phase 6 (Google Play: .aab, listing, closed test with 12
  testers for 14 days). Still open from before: portraits/endings for the new art, the camera cutting feet on wide
  phones, hems in kicks, Hamza's spool, the Windows .exe icon (needs rcedit), a credits screen.
  Same day, second machine synced: latest main pulled, `tools/rig_art/rig_raw/` (original pictures) and
  `store/trailer.mp4` restored from the pack (both git-ignored); the pack and the old Gemini zip (already in
  `inbox/gemini/2026-12-10/`, minus the rejected fighter_inspector.html) kept in `build/`.
- 2026-12-14. Release paused; new Phase V2 (the six redrawn with flair, weapons separate). Prompts written, engine and
  pipeline ready and tried with stand-in pictures. 145 Godot tests, 33 Python tests, soak and audit pass.
  **Next session starts here:** prompts rewritten the same day (new covered designs, no old picture attached);
  references chosen, parts sheets in, all six new
  rigs built and fighting the old ones (`--art=both`, or Options -> FIGHTER ART; the game starts with the old art).
  **Tomorrow starts here:** the user installs the APK from Google Drive, plays new against old and picks. If the new
  six win: make them the default, then round 3 (five weapon pictures), portraits and endings to match.
  Claude's small list: (1) camera: on a wide phone screen it can cut off the feet for a moment during a jump (old
  bug, both arts; `FightView._update_camera`; see it with `--resolution 1517x700 --autoplay --seed=4 --p1=bashir
  --p2=hamza --shot-frame=300`); (2) long hems (Bashir, Mahnaz) hang straight during kicks and Mahnaz's touches the
  floor in a crouch: let the hem follow the thigh; (3) Hamza's kite spool sits half behind his arm.
- 2026-12-11, D5 started. Ending paintings for all six (Gemini) in via `tools/ui/import_endings.py`; "Bo Kata!" KO
  shout in (two takes, the long one on the match-winning KO); package id **`com.abubakar.nokjhok`** (builds named
  `nokjhok*`); release signing scripted (`scripts/make_release_keystore.sh`, `build_all.sh --release`, tested with a
  throwaway key). Debug APK installed on the user's Galaxy A16 (starts clean; the old `com.example.fightergame`
  copy is still on the phone). "Mahnaz" pronunciation: OK for now (user). 142 tests pass; pushed.
  **Next session starts here: D5 continued.** Waiting on the user: making + backing up the release key (then
  `scripts/build_all.sh --release`), an itch.io account, feedback from playing the phone build (Bo Kata, endings,
  tutorial). Claude next: itch.io page text, screenshots and a GIF; credits; then the 5 playtesters.
- 2026-12-11. Game named **Nok Jhok: Rooftop Fighters** ("Bo Kata!" = KO shout, clip requested). D2 done: main.gd
  split, title screen, main menu, options, character select, VS screen (see the D2 boxes). Checks: 132 tests, 50-match
  soak, frame audit pass. Portraits in (all six). D3 done the same day: arcade ladder with continues and endings,
  pause menu with move list and options, volumes, touch size, save file (139 tests, soak clean). D4 done the same
  day: first-launch tutorial, training mode, balance (all six 40–58 %), CPU combos (142 tests, soak, audit pass).
  **Next session starts here: Phase D, session D5** (release keystore + signed builds, itch.io page, playtesters).
  Waiting on the user: Bo Kata clip, the 6 ending paintings, playing the tutorial + arcade, an itch.io account,
  the Android package id.
- 2026-12-10, third session. Phase D, session D2 was next (split `main.gd`, title screen,
  menu, select with portraits, VS screen with the announcer's names). D1 done: Lahore stage, Basant music, announcer
  (see the D1 boxes), plus the Karachi and Gwadar stages from the user's Gemini/ChatGPT images. Title art for D2 is
  `inbox/chatgpt/2026-12-10/art/title_lahore_sunset.png`. Checks: 124 tests, 50-match soak, frame audit all pass.
- 2026-12-10, second session. Phase D planned. Done today:
  repo synced to `main` only (old branches deleted); Claude is the architect and main developer (user's decision),
  other AIs only supply assets, so `AGENTS.md` was folded back into `CLAUDE.md`; Gemini's first delivery reviewed
  and stored in `inbox/gemini/2026-12-10/` (stage + 2 portraits good, audio unchecked, its inspector tool rejected);
  checked the game: 123 tests pass, CPU vs CPU still Ali 77 % … Hamza 29 %. New Phase D (itch.io demo) goes before
  the rest of 2R. **Needs the user:** the game's name, listening to the announcer clips, an itch.io account.
- 2026-12-10 (night): repo cleaned and merged into `main` (prototype, sprite pipeline,
  3D pilot, unused roster rigs removed; history keeps them). Outside-eye review in `docs/REVIEW.md`: start with its
  "What to do next" list.
- 2026-12-10: 3D pilot = no-go; weapons chosen. Hamza fights with a bamboo kite-catcher's pole (two-handed IK grip,
  outline, swing smear, `weapon` hurtbox). The separately drawn hands were tried and rejected. Tests, soak, audit
  pass; Hamza 29 % CPU vs CPU (28 % before).
- 2026-12-09/10: 3D pilot built (TRELLIS → Blender → toon sprites), judged and rejected the same day.
- 2026-12-09 **Next session starts here:** fighter briefs drafted in `docs/briefs/` (one per fighter + a cast
  overview); apply the user's review answers, then the Hamza art pilot (still needs Blender and Hamza's model sheet).
- 2026-12-08 (late): The user played the build on the phone: feels OK, but the art looks cut-and-paste and the movesets too
  similar → new Phase 2R. Voice grunts on hold. Test-build distribution written up in `docs/TESTERS.md`.
- 2026-12-08 (end of session) **Next session starts here:** (1) install the latest APK on the user's phone
  (`adb install -r build/android/fightergame-0.1.0.apk`, rebuild first) and run the Phase 1.5 exit test with the user
  and their daughter; (2) voice grunts (offer a recording script for the user's family; synthesized placeholders
  otherwise); (3) Phase 3. Waiting on the user: review of `data/hype.json`, ears on the audio (incl. parry.wav),
  the 24 ending images.
- 2026-12-08: Mahnaz done but for the ending images: parry (Tide Turn + Tide Turn Strike), Crashing Wave drawn as
  a breaking wave, Waterspout, Storm Surge; poses, taunts, PALAT WAAR, parry sound, ending text + Flow prompts.
  CPU vs CPU she's at 52 % (the parry adds ~7 points; CPU parry rates tuned down to keep her in range).
- 2026-12-08: Adaptive CPU + BEGINNER level; `tools/casual_check.gd`. Phase 1.5 code done; waits for the phone test.
- 2026-12-08: Adrenaline pass (praise, taunts, super banner, afterimages, coloured sparks); `data/hype.json`.
- 2026-12-08: Double-tap dash; camera zoom (fighters about twice as big) and full-width wide-phone layout.
- 2026-12-08: Simple controls in (ATTACK auto combo, SPECIAL + direction, SUPER), 3-button touch layout, stick
  kept on screen. 98 tests pass, soak clean.
- 2026-12-08: Direction change after the user played it on the phone: casual audience, simple controls only,
  bigger fighters, Roman-Urdu praise/taunts, story mode for all six, no ads/IAP/grind. New Phase 1.5 comes before
  Mahnaz. Training mode cut for a tutorial + practice.
- 2026-12-08: Phase 0 exit test passed on the user's Galaxy A16 (Android 16, Mali-G57): steady 60 fps, no
  dropped frames, touch controls work. New fps meter (`--fps`; always on in mobile debug builds, logs to logcat).
  Install/launch/log: `adb install -r build/android/nokjhok-0.1.0.apk`, `adb logcat -s godot`.
- 2026-12-08: Palwasha done but for the ending images. New sim feature: wall-bounce projectiles (`bounces`, `back`)
  and the rear guard (hold toward the opponent to block a ball from behind), 6 tests. Her moveset (racquet reach on
  the punch button, Boast to the far wall and back, Back Wall Drive off her own wall, Racquet Rise, Match Point
  super) meets the frame targets; racquet turned the right way in the rig builder (`rotate`), squash ball drawn
  with a trail, racquet/wall sounds, own back-swing and victory poses. CPU win rate 61 % (Ali 75 %, Hamza 24 %).
  **Next:** Mahnaz (parry sim feature first).
- 2026-12-08: Sana's CPU balance fixed; `test_ai_moves` passes again. The real cause was the CPU: it never
  blocked a projectile already in flight (it only reacted to the thrower's startup frames), so fireball fighters
  won for free. The CPU now blocks, jumps over or hops over (with an `airborne` special) incoming projectiles,
  and anti-airs with its invincible reversal first. Sana: health 95, jab 5, short kicks 8/7 (frame data unchanged).
  CPU win rates (24 seeds): Ali 82 %, Bashir 48 %, Sana 48 %, Hamza 22 %; logged as known issue 5 in
  docs/TESTING.md. New `scripts/balance.sh` runs the table on all cores in seconds, with a timeout per process (one single-process run hung on 2026-12-08; not reproduced, cause unknown).
- 2026-12-08: Sana's poses (chambered front kick, high roundhouse, axe kick up/down, Throttle Slide on her back,
  vertical Kick Start, Sky Axe, Tornado Kick, flying side kick super, leg-stretch intro, fist-up victory) in
  `data/poses/sana.json`; ending text + Flow prompts written. **Next:** Palwasha (wall-bounce projectile sim
  feature first). No fighter has voice grunts yet: shared task, before Phase 2 ends.
- 2026-12-07: plan agreed. Steam replaced by itch.io for PC. Phase 0: templates, build script, roster filter done;
  debug APK builds (30 MB). Waiting for the user's phone.
- 2026-12-07 (session end, work in progress): Sana's moveset written (`data/characters/sana.json`, frame targets
  met, safe slide, no infinites) and her rig attached. Fixed: supers loaded as plain specials (no dim/sound/pose).
  **Open, start here next session:** (1) `tests/test_ai_moves.gd` fails: CPU Sana never fills her meter because she
  loses fast; CPU Sana and Hamza lose every match to CPU Ryokan. Run `tools/balance.gd` (new, unfinished run) to
  see the win table, then tune. (2) Sana's own poses (axe kick, slide, intro/victory) and ending text + prompts.
- 2026-12-07: Bashir done (kushti names, armor on heavies, Dhobi Pachhar command grab, Kushti Charge, Akhara Pound,
  Akhara Lion Slam throw super; combos back to 30 dmg; new shared `special_throw` pose kind). The test runner now
  fails a test that hits a script error (it used to count it as passed).
- 2026-12-07: Ali done (karate normals, Kiai Wave, Chiltan Rising, Hanna Whirlwind, Thousand Lessons super; own
  bow intro and victory; new shared `special_air` pose kind). Ending text written; images need Flow.
- 2026-12-07: Phase 2 started. Hamza has his own moveset (frame targets met, no infinites), special/intro/
  victory/defeat poses, the charkhi on a kite string, cloth sway, CPU uses his super. Ending text written; images
  need Flow (prompts in tools/rig_art/ENDING_PROMPTS.md).
- 2026-12-07: Phase 1 code done (sound, music, effects, measured F1 advantage, frame-data philosophy). Waiting for
  the user's ears on the audio and the 2-player exit test.
