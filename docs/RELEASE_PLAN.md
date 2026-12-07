# Release plan: free version 1.0 on Android (Google Play) and PC (itch.io)

Agreed 2026-12-07. **This is the plan we follow.** Every session starts here, works on the first unchecked item of the
current phase, and ticks boxes when they're done. Change the plan on purpose (write down why), not by drifting.

## The goal
A **free, finished, polished** fighting game with **6 fighters**, released on **Google Play** (Android) and **itch.io** (Windows + Linux, plus the Android APK).
"Finished" means a stranger can install it, understand it, play a full arcade run and versus matches, and nothing
looks or feels like a prototype.

The other 10 fighters stay in the repo (art, rigs, roster) and come later as free updates. They are **not** in the
release build's select screen.

## Decisions

| Decision | Choice | Why |
|---|---|---|
| Launch roster | **Hamza, Bashir, Ali, Sana, Palwasha, Mahnaz** | 3 men, 3 women, all 4 provinces, 6 different archetypes (below). Hamza/Bashir/Ali already play. |
| Price | Free, no ads, no in-app purchases in 1.0 | Ads and IAP bring SDKs, privacy forms and data rules. Free and clean is the fastest way to ship. |
| PC store | **itch.io** (decided 2026-12-07; Steam dropped) | Free to publish, no fee, upload with `butler`. "Pay what you want" lets players donate. Steam stays possible later. |
| Online play | **Not in 1.0.** Local versus only (players can still use Parsec themselves) | Rollback netcode is a big job. The sim is already rollback-ready (tested), so it's version 1.1. |
| Modes | Arcade (6 fights + ending per fighter), Versus (CPU / 2 players), Training, Options | The minimum that feels like a complete fighting game. Story mode is later. |
| Stages | 3 (Lahore rooftop at Basant, Karachi/Lyari street, Gwadar coast) | Enough variety; each is one image plus a few animated layers. |
| Engine/version | Godot 4.7.2, keep the deterministic sim rules in CLAUDE.md | No change. |
| Input | Keyboard, gamepad, touch (exists). Simple-input mode on by default on Android | Phone players can't do quarter circles on glass reliably. |
| Languages | English UI in 1.0; Urdu later | Urdu text rendering (Nastaliq, right-to-left) is its own task. |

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
- [ ] Android debug build runs on the user's phone; measure fps in a CPU vs CPU match.
- [x] Windows and Linux builds export; the Linux build runs a full CPU match. (Windows build not run yet: no Windows PC here.)
- [x] A build script (`scripts/build_all.sh`) produces all three builds; version number in one place.
- [x] Release-only roster filter: the select screen shows only the six (`data/roster.json`, `--all-fighters` for all).
- **Exit:** the current game is installed and playable on a real Android phone at a steady 60 fps.

### Phase 1: Game feel and sound (2–3 sessions)
Make the 3 existing fighters *feel* good. This is the make-or-break of any fighting game, and every later fighter
inherits it.
- [ ] Audio system in the view (reads `FighterSim.events`, never touches the sim): hit, block, whiff, KO, jump,
      land, announcer ("Round 1", "Fight", "K.O."), menu sounds.
- [ ] Music: menu theme + one track per stage (dhol/tabla-led).
- [ ] Hit sparks, block sparks, screen shake and hitstop tuned per hit strength; KO slow-motion.
- [ ] Settle known issue 1 in `docs/TESTING.md` (every normal punishable): set a frame-data philosophy
      (jabs about +1/−1 on block, heavies punishable) and write it into this file.
- [ ] Fix the F1 overlay's advantage numbers (known issue 2) so tuning reads true numbers.
- **Exit:** a 2-player session with someone who hasn't played it; they say hits feel solid.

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

Fighters done: Hamza ☐ · Ali ☐ · Bashir ☐ · Sana ☐ · Palwasha ☐ · Mahnaz ☐

New sim features this phase needs (with tests, deterministic): parry (Mahnaz), tether pull (Hamza's charkhi),
wall-bounce projectile (Palwasha), supers spending meter.

### Phase 3: Modes and menus (3–4 sessions)
- [ ] Title screen, main menu, character select with portraits, stage select, VS splash screen.
- [ ] Arcade mode: 6 fights with rising CPU difficulty, then the ending.
- [ ] Training mode: dummy settings (stand/crouch/block/jump), hitbox and frame-data display, reset position.
- [ ] Options: volume, controls remapping, simple-input toggle, touch layout size, language placeholder.
- [ ] Pause menu with move list (generated from the character JSON).
- [ ] Save file for settings and unlock state (`user://`).
- **Exit:** a full arcade run with every fighter, on PC and on the phone, without touching a keyboard on the phone.

### Phase 4: Stages and presentation (2–3 sessions)
- [ ] 3 stages with parallax layers and light animation (kites, crowd, waves); cosmetic only.
- [ ] HUD final art (health, meter, timer, round markers, names), fonts, game logo.
- [ ] App icon, splash screen.
- **Exit:** screenshots good enough to put on a store page.

### Phase 5: Playtest and balance (2–3 sessions + waiting time)
- [ ] Balance soak across all 36 matchups; fix anything outside 40–60 % win rate or any dominant move.
- [ ] Human playtests (target: 10+ people, mix of phone and PC, some in Pakistan); short survey.
- [ ] Cultural read of names, clothes and endings by someone from each province.
- [ ] Performance on the weakest phone we can get.
- **Exit:** no "unfair" or "confusing" item repeated by more than one tester is left unfixed.

### Phase 6: Store release (2 sessions + store waiting times)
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
- **Scope creep**: no 7th fighter, no online, no story mode before 1.0. Ideas go to the "After 1.0" list below.
- **Phase 2 art quality**: if a fighter's Flow art can't be fixed in the tools after one re-roll, swap the fighter.
- **Phone performance and touch controls**: tested in Phase 0 and Phase 5, not at the end.
- **Play's 14-day closed test**: start it as soon as there's a stable build.

## After 1.0 (not now)
Rollback online play (1.1) · Steam release (if itch/Play go well) · the other 10 fighters as free updates · Urdu UI · story mode (the mela road trip) ·
simple tournament/lobby features · golden replay tests and visual baselines from `docs/STRATEGY.md`.

## Progress log
- 2026-12-07: plan agreed. Steam replaced by itch.io for PC. Phase 0: templates, build script, roster filter done;
  debug APK builds (30 MB). Waiting for the user's phone.
