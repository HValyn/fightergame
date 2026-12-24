# Godot for Python developers: a starter guide for this project

You know Python and the pygame prototype. This guide maps what you know onto Godot and this codebase,
so you can read, run and change the game without learning all of Godot first.

## 1. The 5-minute mental model

| pygame prototype | Godot version |
|---|---|
| `python main.py` | `godot --path godot`, or open the editor and press **F5** |
| `while running:` loop + `clock.tick(60)` | Godot runs the loop. It calls your `_physics_process()` 60 times a second |
| `pygame.draw.rect(screen, ...)` | `draw_rect(...)` inside a `_draw()` function (call `queue_redraw()` to repaint) |
| `pygame.key.get_pressed()` | `Input.is_action_pressed("p1_left")` (actions are named key bindings) |
| a `.py` module | a `.gd` script (GDScript) |
| `class Fighter:` | one class per file: `class_name FighterSim` at the top |
| `import fighter` | nothing to import: any `class_name` is usable everywhere in the project |
| `pytest` | `scripts/run_godot_tests.sh` (our own small runner, same idea) |
| `print()` | `print()` (output shows in the editor's *Output* panel or the terminal) |

**Node** and **scene**: Godot programs are trees of *nodes* (things in the game). A *scene* (`.tscn` file) is a
saved tree. This project keeps that part tiny on purpose: `scenes/main.tscn` is one node with the script
`scripts/view/main.gd`, and everything else is plain code (menus included, see "Menus" below). You hardly need
the visual editor.

## 2. GDScript in 2 minutes (it's Python-shaped)

```gdscript
class_name Box            # this file defines the class "Box"
extends RefCounted        # base class (RefCounted = plain object, freed automatically)

const SPEED := 5.0        # constant; ":=" means "infer the type"
var x: float = 0.0        # typed variable (types are optional but this project uses them)
var hits := []            # Array (= Python list)
var stats := {"hp": 100}  # Dictionary (= dict)

func _init(px: float = 0) -> void:   # constructor (= __init__)
	x = px                           # no "self." needed (self.x also works)

func move(dx: float) -> float:
	if dx > 0 and x < 100:           # and / or / not, like Python
		x += dx
	elif dx == 0:
		pass
	for i in range(3):               # for i in 3:  also works
		hits.append(i)
	return x
```

Differences that will catch you out:
- **Tabs** for indentation (the editor handles this).
- `null` instead of `None`, `true/false` lowercase.
- Integer division: `7 / 2 == 3` when both are ints (use `7 / 2.0` for 3.5).
- `:=` needs a value whose type is known. `var a := some_dict["key"]` is an **error**; write `var a: int = some_dict["key"]`.
- String formatting: `"%s has %d hp" % [name, hp]` (like old-style Python `%`).
- Lambdas: `arr.filter(func(p): return p.alive)`.
- Docstrings are `##` comments above a thing.

The official docs are excellent: https://docs.godotengine.org/en/stable/ (search "GDScript basics").

## 3. How this project is organised

```
godot/
  project.godot            project settings (window size, main scene, 60 ticks/s). Edit via editor or text
  scenes/main.tscn         the only scene: a Node2D running scripts/view/main.gd (which screen is up)
  data/characters/*.json   ALL move data / stats. Change balance here, no code needed
  data/poses/poses.json    rig poses (bone angles) shared by all cutout fighters; <rig>.json = per-fighter tweaks
  scripts/sim/             the game rules: pure logic, like the prototype's fighter.py but cleaner
  scripts/view/            what you see and touch: drawing, input, sound
  scripts/view/fight/      one match on screen: fight_view.gd (camera, effects, world) + fight_hud.gd
  scripts/view/ui/         the menu screens (title, main menu, select, VS, options, pause/results)
  tests/                   tests (test_*.gd, methods named test_*)
  assets/                  generated sprites, stages, and cutout rigs (assets/rigs/<id>/rig.json + parts/)
  tools/                   dev-only scripts: pose_gallery.gd, hitbox_check.gd (run with `godot -s`, see below)
```

The important rule: **`sim/` never draws, and `view/` never changes game rules.** Same as keeping game logic
out of `renderer.py` in the prototype.

| Prototype file | Godot file |
|---|---|
| `fighter.py` | `scripts/sim/fighter_sim.gd` |
| `main.py` (round logic) | `scripts/sim/match_sim.gd` |
| `main.py` (menus, loop) | `scripts/view/main.gd` (screen flow) + `scripts/view/ui/*` + `scripts/view/fight/*` |
| `ai_controller.py` | `scripts/sim/ai_controller.gd` |
| `motion_input.py` | `scripts/sim/motion_detector.gd` |
| `move_system.py` | `scripts/sim/move_resolver.gd` |
| `input_handler.py` | `scripts/sim/input_buffer.gd` + `scripts/view/game_input.gd` |
| `character_defs.py` | `data/characters/*.json` + `scripts/sim/character_data.gd` |
| `animator.py` / `renderer.py` | `scripts/view/fighter_drawer.gd` / `fight/fight_view.gd` |
| (new) cutout animation | `scripts/view/fighter_rig.gd` + `scripts/view/rig_poses.gd` |

## 4. Your first session

1. **Open the project**: run `godot`, click *Import*, choose `nokjhok/godot/project.godot`. The first
   open takes a few seconds while Godot imports everything (it creates a hidden `.godot/` cache folder;
   that's normal and it's git-ignored).
2. **Run it**: press **F5** (or the ▶ button top-right). Any key on the title, ARCADE, pick a fighter with
   **A** (or Enter, or a click).
3. **Read a script**: bottom panel *FileSystem* → `scripts/sim/fighter_sim.gd` opens in the *Script* tab.
4. **Make a balance change** (no code): edit `data/characters/ryokan.json`, e.g. the Fireball's
   `"damage"`, save, press F5 again.
5. **Make a code change**: in `scripts/view/ui/main_menu.gd`, change one of the lines in `ITEMS` (the hint
   under the buttons). Press F5.
6. **Run the tests** from a terminal in the repo root: `scripts/run_godot_tests.sh`.
   Expected: `132 passed, 0 failed` (the number grows).
7. **See hitboxes**: during a fight press **F1**: blue = hurtboxes, red = active hitbox, green = pushbox,
   with state names and frame advantage.

You can edit `.gd` files in VS Code as well. Install the *godot-tools* extension for highlighting.

### Menus (Control nodes, built in code)
The fight is drawn by hand in `_draw()` (immediate mode, like pygame). The menus use Godot's **Control** nodes
instead: `Button`, `Label`, `VBoxContainer`, `TextureRect`. They give keyboard/gamepad focus (arrows move between
buttons, `ui_accept` presses), mouse and touch for free. A few Godot ideas you'll meet in `scripts/view/ui/`:
- **Anchors** place a Control relative to its parent, as fractions: `anchor_top = 0.9` = 90 % down the screen.
  `set_anchors_preset(PRESET_FULL_RECT)` = fill the parent. This is how screens fit wide phones.
- **Theme**: one shared style (fonts, button boxes) in `UiKit.theme()`; every screen sets `theme = UiKit.theme()`.
- **Signals** are callbacks: a screen declares `signal start`, calls `start.emit()`, and `main.gd` does
  `ts.start.connect(to_menu)`. Screens never know about each other; `main.gd` wires the flow.
- **Input order**: a click goes to the Control under it (`_gui_input`), keys go to the focused Control, then
  anything unclaimed reaches `_unhandled_input` (that's where Esc = back lives, in `UiScreen`).
- Screens live on a `CanvasLayer` (layer 2) so they draw above the fight and the touch controls (layer 1).
- A node's **children draw on top of its own `_draw()`**. A screen with a backdrop child draws its content on a
  child Control added after the backdrop (see `ladder_screen.gd`).
- Load textures when the screen is created, not inside `_draw()`: one first loaded during drawing came out white.
- **Saving**: `user://` is a per-game folder Godot gives you (on Linux
  `~/.local/share/godot/app_userdata/Nok Jhok- Rooftop Fighters/`, on Android app-private storage). `SaveData`
  writes `user://save.json` there with `FileAccess`, like `open(path, "w")` in Python. Delete it to start fresh.

Open a screen directly for a screenshot: `godot --path godot -- --screen=select` (title, menu, select,
options, vs, ladder, ending, moves, tutorial, album, results; `--p1=hamza --p2=mahnaz` picks the fighters). The guided first fight
runs by itself on first launch: delete `user://save.json` (or pass `--save=user://fresh.json`) to see it again.

## 5. Common tasks

**Add a new move to a character**: add an entry to `normals` (or `specials`) in the character's JSON.
`button`, `height` (`high/mid/low/overhead`), `heavy`, frame data (`startup/active/recovery`, `hitstun`,
`blockstun`), `hitbox`, `properties` (e.g. `chain_cancel`, `launcher`, `armor`, `projectile`, `weapon`). Then
give it poses in `data/poses/<rig>.json` (an `attack:<move id>` entry) and check it with `tools/hitbox_check.gd`.

**Add a new character**: copy a JSON file in `data/characters/`, change `id`, `name`, stats, colours and moves.
Add it to the release roster in `tools/rig_art/roster.toml` to show it on the select screen, and build its rig with
the `tools/rig_art/` pipeline (README "Art").

**Bigger checks** (each is a Godot script run with `-s`, the Godot equivalent of `python some_tool.py`):
`godot --headless --path godot -s res://tools/soak.gd -- --matches=200` plays random matches and checks the
game never breaks; `-s res://tools/frame_audit.gd` prints a frame-data report. Both also run on
GitHub on every push; see `docs/TESTING.md`.

**Write a test**: add a method `func test_something() -> void:` in any `godot/tests/test_*.gd` file.
Use `check(condition, "message")` and `eq(a, b)`. `sim()` gives you two fighters to step with inputs,
e.g. `s.feed(1, [I("down"), I("down+right"), I("right+punch")])`.

**Tweak an animation pose** (cutout fighters: Hamza, Bashir, Ali): poses are plain numbers in
`data/poses/poses.json`, documented at the top of that file. Each is "bone → angle in degrees", relative to the
parent bone, positive = the tip moves toward the opponent. Render every pose of one fighter to a PNG and look:
`godot --path godot -s res://tools/pose_gallery.gd -- --rig=bashir --out=/tmp/poses.png`. To change one fighter
only, put the changed bones in `data/poses/<rig>.json` (see `ali.json`). After changing attack poses run
`godot --headless --path godot -s res://tools/hitbox_check.gd`: it prints how far each move's fist/foot is from
its hitbox (the tests fail above 10 px).

*How the rig is drawn (the Godot bit):* Godot has `Skeleton2D`/`Bone2D` nodes for this, but nodes added to the
scene would be drawn on top of the fight's `_draw()` (and so over the HUD). So `fighter_rig.gd` does the same maths
itself: every frame it walks the bone list, multiplies `Transform2D`s down the tree (parent × local, like matrix
`@` in numpy), and calls `draw_set_transform_matrix()` + `draw_texture()` for each part, sorted by `z`. The pose is
a pure function of the sim state (`rig_poses.gd`), so hitstop, replays and frame-data changes just work.

**Add a cutout fighter from the 16-fighter roster**: art goes through `tools/rig_art/` (see `docs/RIG_PLAN.md`);
`build_rig.py` writes `assets/rigs/<id>/`. The game uses a rig when its `rig.json` `moveset` matches a
character id in `data/characters/`.

**Change controls**: `scripts/view/game_input.gd`, at the `KEYS` and `PAD_BUTTONS` tables at the top.

**Change the touch layout**: `scripts/view/touch_controls.gd`, at the `buttons` positions (screen is 1200×700).

## 6. When something goes wrong

| Symptom | Fix |
|---|---|
| `Could not find type "Something"` | You added a new `class_name` file. Run `godot --headless --path godot --import` (or open the editor once) |
| `Cannot infer the type of "x"` | Replace `var x := ...` with `var x: TypeName = ...` |
| New sprites don't show up | Run `pipeline.py process` (it re-imports), or open the editor once so it imports the PNGs |
| Red error in the *Debugger* panel while playing | Click it to jump to the line. The game keeps running so you can inspect |
| Export fails with "No export template found" | Templates missing or for another Godot version: *Editor → Manage Export Templates → Download and Install* |

## 7. Exporting (making the actual game files)

"Exporting" is Godot's word for building. Godot doesn't compile your game: it packs the project's files into a
`.pck` archive and glues it to a prebuilt engine binary for each platform, the **export template**. That's why
the templates must be installed once (`~/.local/share/godot/export_templates/4.7.2.stable/`, about 1 GB) and must
match the editor version exactly.

- **From the command line (what we use):** `scripts/build_all.sh` builds everything into `build/`;
  `scripts/build_all.sh android` builds only the APK. It's like `python -m build`: one script, repeatable.
- **From the editor:** *Project → Export…* shows the same three presets (**Android**, **Linux**, **Windows**);
  they're stored in `godot/export_presets.cfg`, which is a plain text file you can diff.
- **Android** additionally needs the Android SDK and JDK 17 (set in *Editor → Editor Settings → Export → Android*)
  and a *keystore*, the key an APK is signed with. Debug builds use a throwaway debug key; the release key is created
  once with `scripts/make_release_keystore.sh` (it asks you for a password) and must never be lost (you can't
  update the app without it). `scripts/build_all.sh --release` signs with it; Godot picks the key up from the
  `GODOT_ANDROID_KEYSTORE_RELEASE_*` environment variables the script sets, so no password is stored in the repo.
- **On the phone:** enable USB debugging, connect the cable, then `adb install -r build/android/nokjhok-*.apk`
  (`adb` lives in `~/Android/Sdk/platform-tools/`). `adb logcat -s godot` shows the game's `print()` output, like
  a terminal for the phone.
- The version number lives only in `godot/project.godot` (`config/version`); the build script copies it into the
  presets.

