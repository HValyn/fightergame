# Gemini delivery, 2026-12-10

Raw files as Gemini sent them. Nothing here is in the game yet. `inbox/` sits outside `godot/`, so Godot never
imports it and it doesn't end up in builds.

| File | Verdict | To use it in the game |
|---|---|---|
| `art/stage_lahore_rooftop.jpg` (1344x756) | Good concept, close to usable | Split into layers (sky, far city, near roofs, floor), resize to 1200x700 with the floor on `FT.GROUND_Y`, add `godot/assets/stages/lahore/manifest.json` (format at the top of `godot/scripts/view/stage_art.gd`). |
| `art/portrait_hamza.jpg` (1024x1024) | Good, fits `docs/briefs/hamza.md` | Select/VS/results UI only. Painted style differs from the cutout rigs; jacket colours should match the rig. |
| `art/portrait_mahnaz.jpg` (1024x1024) | Good | Same as Hamza. |
| `audio/announcer_battle_cues.wav` (13.6 s, 24 kHz mono) | Not listened to yet | 10 lines with clean gaps. Someone must listen and name them, then cut into one file per cue. |
| `audio/announcer_roster_callouts.wav` (14.9 s) | Not listened to yet | 8 lines for 6 names: find out what the extra 2 are. |
| `audio/final_round_at_sunrise.mp4` (65.7 s video) | Not listened to yet | Convert to `.ogg` (needs ffmpeg, not installed here) and find a clean loop point. Would replace the synthesized `menu.ogg`. |

Left out: `tools/fighter_inspector.html`. It can't read our character JSON (expects `moves`/`onBlock`) and its
built-in numbers are invented (Hamza 950 HP, "zoner"). Use `godot/tools/frame_lab.gd` and `scripts/balance.sh`.

AI-generated: list these in the itch.io/Play AI-content disclosure and the credits.

## Second batch (same day, from `inbox/PROMPTS_2026-12-10.md`)
| File | Used? |
|---|---|
| `art/stage_karachi_street.jpg` | **Yes**: the Karachi stage. |
| `art/stage_gwadar_coast.jpg` | No: crates and oars in the front corners where fighters stand (ChatGPT's is used). |
| `art/lahore_rooftop_empty.jpg` | Spare: the Lahore stage without people; candidate for menu backgrounds. |

Audio: done. Music = `godot/assets/audio/music/basant.ogg`, announcer = `godot/assets/audio/voice/` (see the
importers in `tools/audio/`).
