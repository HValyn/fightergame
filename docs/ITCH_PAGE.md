# itch.io page (2026-12-15)

**Live:** https://2010ee146.itch.io/nok-jhok (Public since 2026-12-17; release announcement posted the same day).
The YouTube trailer is public too (2026-12-17).

Everything to paste into the itch.io project form. Screenshots and the GIF are in `store/itch/`
(made with `scripts/store_shots.sh`). Cover: `store/itch/cover.png` (630x500; `cover_2x.png` if itch.io asks for a larger one),
made from Gemini's group picture by `tools/ui/import_icon.py`.

## Form fields
- **Title:** Nok Jhok
- **Project URL:** `nok-jhok` (itch.io gives `<your-name>.itch.io/nok-jhok`)
- **Short description / tagline:** A free 2D fighting game with six heroes from modern Pakistan. Easy controls, no ads.
- **Classification:** Games · **Kind:** Downloadable · **Release status:** In development
- **Pricing:** No payments (free). Leave "donations" off for now.
- **Uploads:** the Android APK, the Windows `.exe` and the Linux build from `scripts/build_all.sh --release`
  (tick the platform on each upload). Upload with `butler` or the web form.
- **Genre:** Fighting · **Tags:** fighting, 2d, local-multiplayer, story-rich, pakistan, cartoon, casual, android
- **AI generation disclosure:** Yes (tick the boxes for graphics, sound/music and code/text).
- **Accessibility / inputs:** Keyboard, Gamepad, Touchscreen · **Multiplayer:** Local versus (same screen)
- **Languages:** English
- **Community:** Comments on (that's where the testers' feedback goes)

## Page text (paste below the screenshots)

**Nok Jhok** is a free 2D fighting game set in today's Pakistan: six fighters, six cities, one crooked TV
tournament.

- **Story mode:** each fighter has their own story and ending, and there's a final scene once all six are done.
- **Easy to play:** one button for combos, one for specials, one for the super. Your first fight shows you the rest.
- **Never hopeless:** getting beaten up fills your JAWAB; press attack to break out and throw them off.
- **Two players** on one keyboard, with gamepads or on one phone; practice mode, seven stages with their own music.
- **Sticker album:** every fight wins you a sticker of your opponent.

Free. No ads, no purchases, no data collected. This is an early version, so please tell us in the comments what
you liked and what you didn't.

### Controls
| | Keyboard | Phone |
|---|---|---|
| Move, jump, crouch | Arrow keys | Left side of the screen |
| Attack (hold or mash = combo) | A | ATTACK |
| Special (+ a direction) | S | SPECIAL |
| Super (when the bar is full) | D | SUPER |
| Block | Hold away from the opponent (down + away blocks low) | same |
| Dash | Double-tap forward | same |
| Pause | Esc | ❚❚ |

Player 2 on the number pad: 8456 to move, 1 attack, 2 special, 3 super. Gamepads work too.

### Made with
Made in Godot. The art and music were made with the help of generative AI.

### Install
- **Android:** download the APK, open it, and allow installs from your browser or Files app when asked.
  Had an early test version? Uninstall it first, or Android says "App not installed".
  Android 7 or newer. (Google Play version coming later.)
- **Windows:** download, unzip, run `nokjhok.exe`. Windows may warn about an unknown publisher: "More info", then
  "Run anyway".
- **Linux:** download, unzip, run `nokjhok.sh`.

## Devlog: 0.3.3 (2026-12-29)
Post as a devlog ("Write devlog" on the project page) when the new builds are up. Attach `store/itch/fight.gif`.

> **Nok Jhok 0.3.3: everybody gets a turn**
>
> Thanks to everyone who played the first demo. When we watched people play, three things stood out: whoever
> started a combo won the fight, the tutorial got in the way, and the moves felt the same. This update fixes those.
>
> - **JAWAB:** take a beating and your JAWAB fills up. Press attack and you break out and throw them off.
>   Combos also knock the other fighter away after three hits, so the fight keeps changing hands.
> - **A real first fight** instead of the tutorial, with a big FIGHT button on the main menu.
> - **Fighters that move better:** they turn their bodies into punches, both arms show, feet stay on the floor,
>   hits look different high and low, and the camera stays close.
> - **More moves:** a second combo and a dash attack for everyone.
> - **Sticker album:** win a sticker of your opponent after every fight.
> - **Two players on one phone** (first version, tell us how it feels).
> - Stories remember where you stopped, and every story scene can be skipped.
>
> Android: this installs over 0.1.0. Tell us what you think in the comments!

## Before publishing (checklist)
- [ ] Release key made (`scripts/make_release_keystore.sh`), builds made with `scripts/build_all.sh --release`
- [x] Cover image (630x500) and the new app icon in (2026-12-15)
- [ ] Developer name on the itch.io profile (open; the release certificate says Khelo Kudo, players never see that)
- [ ] Screenshots from `store/itch/` uploaded in this order: story dialogue, a fight, character select, VS, ladder
- [ ] The GIF as the first media item (itch.io plays GIFs on the page)
- [x] Visibility: Public (2026-12-17)

## Trailer (YouTube, then linked on the itch.io page)
`store/trailer.mp4` (49 s, 1080p), made by `scripts/make_trailer.sh` (records real fights, ~2 min; not in git).
The same script remakes `store/itch/fight.gif` under 3 MB. On itch.io: Edit game -> "Gameplay video or trailer" ->
paste the YouTube link.

- **Title:** Nok Jhok: Rooftop Fighters | Free 2D fighting game from Pakistan (Trailer)
- **Description:**

  Six fighters from six cities of Pakistan, a story for each, and one crooked TV tournament.
  Easy one-button combos on phone or PC. Free, no ads.

  Play it free on itch.io: <itch.io link>
  Android and PC (Windows, Linux). Made in Godot; art and music made with the help of generative AI.

- **Tags:** fighting game, indie game, Pakistan, 2D fighter, Godot, free game, Android game
- **Category:** Gaming · **Made for kids:** No · **Altered or synthetic content:** No (it's game footage)
