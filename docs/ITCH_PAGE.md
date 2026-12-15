# itch.io page draft (2026-12-15)

Everything to paste into the itch.io project form. Screenshots and the GIF are in `store/itch/`
(made with `scripts/store_shots.sh`). The cover image (630x500) comes from the prompt in
`docs/PROMPTS_STAGES_MUSIC.md`; until then use `store/itch/cover_stand_in.png`.

## Form fields
- **Title:** Nok Jhok
- **Project URL:** `nok-jhok` (itch.io gives `<your-name>.itch.io/nok-jhok`)
- **Short description / tagline:** A free 2D fighting game with six heroes from modern Pakistan. Easy controls, no ads.
- **Classification:** Games · **Kind:** Downloadable · **Release status:** In development
- **Pricing:** No payments (free). Leave "donations" off for now.
- **Uploads:** the Android APK, the Windows `.exe` and the Linux build from `scripts/build_all.sh --release`
  (tick the platform on each upload). Upload with `butler` or the web form.
- **Genre:** Fighting · **Tags:** fighting, 2d, local-multiplayer, story-rich, pakistan, cartoon, casual, android
- **AI generation disclosure:** Yes. See the "Made with" paragraph below for what, exactly.
- **Accessibility / inputs:** Keyboard, Gamepad, Touchscreen · **Multiplayer:** Local versus (same screen)
- **Languages:** English
- **Community:** Comments on (that's where the testers' feedback goes)

## Page text (paste below the screenshots)

**Nok Jhok** is a free 2D fighting game set in today's Pakistan. Six heroes, six cities, one tournament, and one
smiling man behind all of it.

*Nok jhok* is the playful squabbling of people who end up friends. Nobody here is a villain except the one who
deserves it: every fighter is the hero of their own story.

**The six**
- **Hamza**, a Lahori kite-flyer with a bamboo kite-catcher's pole
- **Bashir Pehlwan**, a Gujranwala wrestler with a wooden mugdar
- **Ali Changezi**, a karate teacher from Quetta
- **Sana**, a Karachi delivery rider and taekwondo black belt, with a tape-ball cricket bat
- **Palwasha**, a squash champion from Peshawar
- **Mahnaz**, a marine-biology student and free-diver from Gwadar, with a boat's oar

**Story mode.** Seth Jalal's Grand Mela, a fighting tournament on his own TV channel, tours the country. He
holds something each hero loves: a kite-string factory, an akhara's land papers, a student's contract, a hundred
riders' bikes, a club's stolen trophies, a trawler on a turtle beach. Fight the other five, find out you're all
being used, then face his champion and the man himself. Every story ends in its own ending, and when all six are
done there's one more scene.

**Made for everyone.** One button for a combo (hold it or mash it), one for specials (add a direction for a
different one), one for the super. Hold away from your opponent to block. The CPU adapts: lose and it eases off,
win easily and it pushes back. A one-minute tutorial runs the first time you play.

**Also:** two-player versus on one keyboard or with gamepads, practice mode with a move list, seven stages
(Lahore rooftop, Karachi street, Gwadar coast, a Gujranwala akhara, Hanna Lake, Qissa Khwani bazaar, and a TV
studio), recorded music for each.

**Free. No ads, no purchases, no account, no data collected.** This is an early version: tell us in the comments
what felt good and what didn't.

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
Built in Godot 4 by Khelo Kudo *(the user's studio name, if chosen)*. Generative AI was used, and we want to be
clear about where:
- **Art:** the fighters, portraits, stages and endings were generated with Google Gemini and ChatGPT image models
  from our own descriptions, then cut into parts and animated as cut-out puppets in our own tools.
- **Music:** generated with Google Gemini from our own descriptions; loops edited by us.
- **Code and story text:** written with the help of Claude (Anthropic), designed and reviewed by us.
- **Sound effects:** synthesized in code. **Fonts:** Noto Sans and Noto Nastaliq Urdu (SIL Open Font License).

### Install
- **Android:** download the APK, open it, and allow installs from your browser or Files app when asked.
  Android 7 or newer. (Google Play version coming later.)
- **Windows:** download, unzip, run `nokjhok.exe`. Windows may warn about an unknown publisher: "More info", then
  "Run anyway".
- **Linux:** download, unzip, run `nokjhok.sh`.

## Before publishing (checklist)
- [ ] Release key made (`scripts/make_release_keystore.sh`), builds made with `scripts/build_all.sh --release`
- [ ] Cover image (630x500) and the new app icon in
- [ ] Studio name decided and filled in above ("Made with")
- [ ] Screenshots from `store/itch/` uploaded in this order: story dialogue, a fight, character select, VS, ladder
- [ ] The GIF as the first media item (itch.io plays GIFs on the page)
- [ ] Visibility: "Restricted" (only people with the link) for the testers first, then "Public"
