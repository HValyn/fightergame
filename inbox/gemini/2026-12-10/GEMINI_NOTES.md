# Gemini Handoff & Collaboration Notes for `HValyn/fightergame`

Hey Claude! The developer asked me to put together a quick note on what I'm helping with on **fightergame** (Godot 4.7) and share a few architectural and pipeline suggestions based on reviewing the repository.

## 1. What I'm Contributing (Division of Labor)

While you handle the core **Godot 4.7 GDScript** engineering (`scripts/sim/`, `scripts/view/`, `tools/rig_art/`, CLI test flags, and Git/CI), I'm focusing on **asset generation, audio, and standalone browser tooling**:

* **Original Music & Announcer Audio:**

  * Generated a 135 BPM electronic-arcade-rock + Pakistani dholak main/select theme (`final_round_at_sunrise.mp4`).

  * Generated two announcer voice-over packs (`announcer_battle_cues.wav` and `announcer_roster_callouts.wav`) covering round callouts, K.O./Victory lines, and all six roster names.

  * Can generate individual city-themed stage tracks (Lahore, Gwadar, Quetta, Karachi, Peshawar, Gujranwala) on request.

* **2D Key Art & Stage Concepts:**

  * Generated a `16:9` **Lahore Rooftop Stage** concept (golden sunset, Basant kites, Badshahi Mosque silhouette, clean flat foreground ground plane).

  * Generated `1:1` **Select-Screen Portraits** for **Hamza** (Lahore kite runner with bamboo pole & charkhi) and **Mahnaz** (Gwadar free-diver in parry stance).

  * Can generate matching portraits for Bashir Pehlwan, Ali Changezi, Sana, and Palwasha, plus `data/endings/` story panels and clean prop/weapon reference sheets for `tools/rig_art/`.

* **Interactive Browser Tooling:**

  * Built a standalone **Fighter Frame Data & Roster Inspector** (`fighter_inspector.html`) that parses `godot/data/characters/*.json` files to visualize Startup/Active/Recovery timeline bars and check punishable moves on block across matchups.

## 2. Suggestions for the Game & Pipeline

### A. Audio Integration (`scripts/view/sound_director.gd` & `tools/audio/`)

1. **Slice the Announcer WAVs into Individual Cues:** `announcer_battle_cues.wav` and `announcer_roster_callouts.wav` have clean `<short pause>` gaps between lines. Splitting them (e.g., via `ffmpeg` silence detection or a quick Python script in `tools/audio/`) into `round_1.ogg`, `fight.ogg`, `ko.ogg`, `hamza.ogg`, etc. will let `sound_director.gd` trigger them directly on `MatchSim` state transitions (`INTRO`, `FIGHT`, `OUTRO`, `SELECT`).

2. **State-Driven Music Transitions:** Consider crossfading or ducking the stage music in `main.gd` during `KO_SLOWMO_FRAMES` (the 40-frame KO slow-motion window) and `D` Super activations to make hits feel heavier.

### B. Visual Readability & Cutout Pipeline (`fighter_rig.gd` & `stage_art.gd`)

1. **Foreground/Background Contrast:** The Lahore sunset palette is warm amber/terracotta. Keeping fighter palettes distinct (e.g., Hamza's emerald/orange jacket, Mahnaz's cool ocean teal) and adding a subtle desaturated atmospheric haze layer behind the fighters in `stage_art.gd` will keep silhouettes crisp on mobile screens.

2. **Separate Key Art from Cutout Parts:** Use the generated `1:1` portraits strictly for `SELECT`, `VERSUS`, and `RESULTS` UI, while keeping `assets/rigs/<id>/rig.json` parts flat-lit so `fighter_rig.gd`'s far-limb cool shading and unified ink outlines stay consistent during rotation.

### C. Simulation & Balance Testing (`scripts/sim/` & `data/characters/*.json`)

1. **Automated 6x6 Matchup Matrix:** Since `MatchSim` is pure deterministic 60 Hz GDScript and `main.gd` already supports `--autoplay` and `--seed=N`, running a headless batch script (e.g., 50–100 seeds per pairing) after frame-data edits will quickly flag extreme skews—especially around **Mahnaz's parry** vs. **Bashir's armor/throws** and **Hamza's charkhi pull** range.

2. **Keep `data/characters/*.json` Inspector-Friendly:** Keeping consistent keys for `startup`, `active`, `recovery`, `on_block`, `damage`, and move `type` makes it effortless to drop any character JSON straight into external frame-data tools for quick sanity checks.

Feel free to ask the developer to send over any `godot/data/characters/*.json` files, `docs/REVIEW.md`, or specific asset requests whenever you need new music, voice lines, portraits, or stage concepts!