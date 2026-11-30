# Testing strategy and the game's potential

Written 2026-11-30, after the cutout rig landed (docs/RIG_PLAN.md steps 1-5). Two parts: **how to test the game
automatically**, and **what this game could be**, seen as a designer, a storyteller and an engineer. The second part
decides what the first part should protect.

---

## Part 1: Automated testing

### What we already have
- **The deterministic sim** (`godot/scripts/sim/`): no wall clock, no global RNG, seeded AI. This is the single
  most valuable thing in the codebase. Every test idea below builds on it.
- 57 Godot tests (frame data, blocking, specials, motions, match flow, rig poses, hitbox alignment) and 35 Python
  tests (art pipelines).
- CPU vs CPU already runs headless and is checked for determinism (`test_match.gd`).
- Screenshots from the command line (`--autoplay --seed --screenshot --shot-frame --hitboxes`), the pose gallery
  and the hitbox check.

What's missing is scale (thousands of matches, not a handful), the questions a *designer* asks (is it fair, is it
fun, is anything broken), regression protection for game feel, and running it all on every push.

### The test pyramid for a fighting game

| Layer | Question it answers | How | When |
|---|---|---|---|
| 1. Rule tests | Does this move do what its data says? | existing `tests/test_*.gd` | every push |
| 2. Invariant fuzzing | Can any input sequence break the game? | random/adversarial inputs, check invariants every frame | every push (short), nightly (long) |
| 3. Golden replays | Did a change alter how the game *plays*? | recorded inputs + state hashes at checkpoints | every push |
| 4. Balance soak | Is any fighter or move too strong? | thousands of seeded CPU matches -> stats report | nightly / on demand |
| 5. Frame-data audit | Which moves are unsafe, which combos loop? | static analysis of the JSON + a combo search | on JSON change |
| 6. Visual regression | Do the fighters still look right? | pose galleries + scripted screenshots vs approved baselines | on art/pose change |
| 7. Performance | Does it hold 60 fps on a cheap phone? | headless sim timing + `--quit-after` render timing | weekly, before releases |
| 8. Human playtests | Is it fun? Does it feel right? | match telemetry + a short survey | every milestone |

### 2. Invariant fuzzing (build first)
A headless runner, `godot/tools/soak.gd`, that plays N matches with random or AI inputs and checks after **every** frame:
- health within `[0, max]`, meter within `[0, MAX]`, positions inside the stage, nobody under the floor;
- no fighter stays in one state longer than its frame data allows (stuck-state detector), and an attack's
  `attack_frame` never passes `startup + active + recovery`;
- at most one projectile per player; hitstop and hitstun counters never go negative;
- every round ends (KO or time) and every match ends;
- **rollback check**: snapshot the state, simulate k frames, restore, re-simulate, compare hashes. This proves
  rollback netcode is possible before we build it.

Input sources: pure random (cheap and surprisingly effective), "mashers" (spam one button plus random directions),
motion-input generators (quarter circles at random timings), and the existing `AIController` at all difficulties.
On failure, print the seed and the frame so the run can be replayed exactly.

### 3. Golden replays (feel regression)
Record `(seed, characters, inputs per frame)` for ~20 representative matches and store a state hash every 60 frames
in `godot/tests/replays/*.json`. A test replays them and compares hashes. Any change to sim code or frame data that
alters gameplay turns the test red. Then you decide: a bug, or an intended change (re-record with
`--update-replays`). This is how fighting-game teams stop "small" fixes from silently changing how a character plays.

### 4. Balance soak (the designer's dashboard)
`soak.gd --balance` runs every matchup × difficulty × ~200 seeds (all 3 movesets today: 9 matchups × 200 = 1,800
matches, a few minutes headless) and writes a report (CSV + an HTML page):
- win-rate matrix with confidence intervals (flag any matchup outside 40-60%);
- average round length, time-outs, damage per hit, combo lengths;
- usage and hit rate of every move (a move nobody uses is dead design; a move that wins every exchange is broken);
- comebacks: how often the player behind at half health wins.

Caveat: CPU-vs-CPU balance only reflects *the AI's* playstyle. It finds outliers and broken moves, not true balance.
Pair it with layer 5 and with human data (layer 8).

### 5. Frame-data audit and combo search
A Python script over `godot/data/characters/*.json` (no Godot needed):
- advantage on block for every move -> a table of what's punishable, and by which of the opponent's fastest moves;
- range check: hitbox reach vs the opponent's hurtbox at each spacing;
- **combo search**: breadth-first search over `chain_cancel` / `special_cancel` / `super_cancel` links, using the
  hitstun vs startup arithmetic. It reports the most damaging combo per character and any **loop** (an infinite).
  It finds the "Titan does 70% off one light punch" kind of problem before players do.

### 6. Visual regression
- Pose galleries per rig (`tools/pose_gallery.gd`) rendered into `tests/baselines/` and compared with a tolerant
  pixel diff (anti-aliasing changes are fine; a limb pointing the wrong way is not).
- Scripted scenario screenshots: walk, jump, each normal at its active frame, block, knockdown, for each rigged
  fighter. The same images make a nice "move list" page for the team.
- Keep `hitbox_check.gd` as a hard test (already done): art can't silently drift from gameplay.
- Needs a GPU/display. On CI use a software renderer (`xvfb-run` + Mesa) or run this layer locally.

### 7. Performance
- Headless: sim frames per second for a full match (budget: well under 1 ms per frame for both fighters, so
  rollback can re-simulate 8 frames inside one 16 ms frame).
- Rendered: average and worst frame time with `--quit-after=3600` on the oldest Android device we can find.

### 8. Human playtests
- Every match writes a small telemetry JSON (characters, inputs-per-second, moves used, damage, round results,
  rage-quits = window closed mid-match). Opt-in, local first.
- A 5-question survey after a session: which character, what felt good, what felt unfair, would you play again,
  what confused you.
- Playtest in Pakistan with the target audience early (see Part 2). Automated tests can't tell us whether Bashir
  *feels* like a pehlwan.

### CI
GitHub Actions, two workflows:
- **push / PR**: Python tests, Godot tests (`godot --headless`), 50-match fuzz, golden replays, frame-data audit.
  About 3-5 minutes.
- **nightly**: 2,000-match balance soak plus a long fuzz; uploads the HTML report as an artifact. Visual regression
  when a runner with a display is available.

### Order of work
1. `soak.gd` with invariants + rollback check, run from the test suite (short) and by hand (long).
2. Golden replays.
3. Balance report.
4. GitHub Actions for 1-3 plus the existing tests.
5. Frame-data audit + combo search.
6. Visual baselines.
7. Telemetry + first human playtest.

---

## Part 2: The game's potential

### As a storyteller: what this game is about
Fighting games are told through **characters, places and rivalries**, not cutscenes. This roster already has a
rare thing: **contemporary Pakistan, told through how its people actually fight and play**. That means kushti and
malakhro, lathi and attan footwork, Lyari boxing, Peshawar squash, Lahore rooftop kite-fighting. Almost no
fighting game has done this, and the audience at home and in the diaspora is large.

The structure of the roster *is* the story engine: **4 provinces × (urban, rural) × (man, woman)**. Every
character has a natural mirror:
- **Same province, city vs village**: Hamza (Lahore rooftops) vs Bashir (village akhara): new Pakistan meets the
  old discipline. These pairs give rivalries and mentorships for free.
- **Same setting, different province**: the four rural women (Rani, Marvi, Shazia, Haani) share a stage of
  dignity under pressure; the four urban men a stage of hustle.

**A frame that suits it:** not a tournament of death. Something warmer and true to the place, for example a
**travelling mela**: a season-long festival circuit that crosses the country (Walled City at Basant → Lyari →
Qissa Khwani → Swat → Thar → Gwadar → Quetta), where the best of each province compete for a prize that matters
to each of them differently. Each fighter has a personal stake rooted in their place:
- Bashir: keeping his akhara alive;
- Mahnaz: her coastline and its fishing families;
- Marvi: water in the Thar;
- Palwasha: Peshawar's squash legacy;
- Hamza: bringing back the rooftop kite festival.

The arcade ending of each fighter is a short illustrated vignette. Story mode is the road trip, and every stage
is a stop on it.

**Guardrails** (already in the art preamble: "grounded and respectful, not a caricature"):
- No sectarian, ethnic or political conflict as entertainment. Characters with real-world trauma in their
  communities (for example Ali, a Hazara from Quetta) are written with dignity, not as a backstory device.
- Women characters fight in their own styles and clothes, without fan-service.
- Get **cultural readers from each province** to review names, clothes, slang and endings before release.

### As a designer: what makes it play differently
- **Archetypes are already distinct**: rushdown (Hamza), grappler with armor (Bashir), shoto (Ali), staff zoning
  (Rani), boxer without kicks (Shahzaib), counter-fighter (Mahnaz), cloth-whip control (Haani), and so on. That's
  a healthy spread. Keep each character's *one big idea* obvious in the first 10 seconds of play.
- **Culture as mechanics, not just skins**, a few hooks to prototype:
  - *Charkhi string* (Hamza): a tether projectile that pulls on hit, kite-fighting as a fighting style.
  - *Malakhro belt* (Mureed): a grab with two ranges, true to the sport's grip on the belt.
  - *Dhol momentum*: the crowd and a dhol rhythm build with aggression and fill the super meter. This is also a
    natural home for music.
  - *Stage moments*: kites falling on the Basant stage, the tide in Gwadar. Keep them cosmetic in ranked play.
- **Accessibility**: the touch controls exist, and Pakistan is a mobile-first market. Add a simple-input mode
  (one button + direction for specials) that is clearly marked, so newcomers can play, without breaking
  competitive play.
- **Scope honestly**: 16 fighters is a lot. A strong **vertical slice** is 4 fighters (Hamza, Bashir, Ali plus one
  woman, e.g. Marvi or Ayesha), 2 stages, arcade mode with endings, sound, training mode. Then expand by province.

### As an engineer: what we have, what it enables, what's risky
**Strengths**
- *Deterministic, separate sim* → **rollback netcode** (the modern standard for online fighting games) is within
  reach. So are replays, spectating, automated balance, and even training AI from replays.
- *Cutout rig driven by frame data* → a new move costs a few lines of pose JSON, not 20 painted frames.
  Frame-data changes retime animations automatically, and art can't drift from hitboxes (tested). This is what
  makes 16 fighters feasible for a tiny team.
- *Data-driven characters* (JSON) → balance changes without code, and they're easy to audit and diff.
- *Godot* → free, small builds, exports to Android, Windows, Linux and the web.

**Risks**
- **AI-generated art**: style drift between fighters, inconsistent proportions (we already corrected four sheets
  with per-part scales), and platform disclosure rules (Steam asks for an AI-content disclosure). Plan for a
  human art pass on the final roster, at least faces, hands and key poses.
- **Game feel** is the make-or-break: hitstop, screen shake, sound, hit sparks. These aren't tested by any of the
  above except human playtests; budget time for them.
- **Netcode** before launch, not after. The determinism tests in Part 1 are the foundation.
- **Low-end devices**: keep texture sizes small (the rigs are already ~2.6 MB for all 16), and test on real phones.

### Where it could go
1. **Vertical slice** (4 fighters, 2 stages, sound, training mode, arcade endings) + the test harness and CI from
   Part 1.
2. **Playtest in Pakistan** (universities, gaming cafés, local fighting-game communities) and with the diaspora
   online.
3. **Android release** of the slice (free or cheap), then **Steam** with rollback netcode and the full roster.
4. Long term: community tournaments, a character per season, and possibly a story-driven single-player road trip
   for players who don't play fighting games competitively.

The pitch in one line: **"Pakistan's own fighting game: sixteen fighters, four provinces, one mela."**
