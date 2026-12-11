# Sending test builds to people

Until Google Play is set up (Phase 6), testers get the files directly. Builds are debug-signed with
`~/.local/share/godot/keystores/debug.keystore`. **Back that file up.** Android only installs an update over an
older copy if both were signed with the same key, so if the key is lost, every tester has to uninstall first.
Since 2026-12-11 the package is `com.abubakar.nokjhok` (was `com.example.nokjhok`): it installs as a new app
next to any old test copy, which testers can uninstall. Public builds (itch.io, Play) are signed with the
**release** key instead: `scripts/make_release_keystore.sh` once, then `scripts/build_all.sh --release`.

## Make the builds
```bash
scripts/build_all.sh            # android + linux + windows, into build/
```
- Android: `build/android/nokjhok-0.1.0.apk` (~60 MB). Send this one file.
- Windows: `build/windows/nokjhok.exe` (game data is embedded; one file). Zip it before sending: mail and
  chat apps block bare `.exe` files.
- Linux: `build/linux/nokjhok.x86_64` (+ `nokjhok.sh`).

Raise `config/version` in `godot/project.godot` before each round you send out, so testers and bug reports can
name the version.

## How to send
| Way | Good for | Notes |
|---|---|---|
| Google Drive (or Dropbox) link | a handful of friends and family | Upload the APK, "anyone with the link", send the link. Easiest. |
| WhatsApp, as a **document** | family | Attach as a document, not as media. Some phones warn about APKs from chats. |
| itch.io page set to **restricted / draft** (password) | 10+ people, PC and phone | Free account. One page with all three builds, a version history and a comment section. Turns into the real store page later. |
| Google Play **internal testing** | up to 100 Android testers, auto-updates | Needs the $25 developer account, the package name change and a release key (Phase 6 items). New personal accounts must also run a **closed test with 12+ testers for 14 days** before they may publish, so starting it early saves time. |

Recommendation now: Drive links to a few people while the art is being redone, and open the itch.io restricted
page plus the Play closed test in Phase 4/5 as the release plan says.

## Message to paste for Android testers
> Thanks for testing! It's a free fighting game I'm making, an early build, so the art is not final.
> 1. Open the link on your phone and download `nokjhok-0.1.0.apk`.
> 2. Tap the file. If Android asks, allow "Install unknown apps" for your browser/Files app.
> 3. If Google Play Protect says "unrecognised app", tap *More details → Install anyway*. It's unsigned by Play,
>    not harmful.
> 4. Samsung phones: if it says the install is blocked, turn off *Settings → Security and privacy → Auto Blocker*
>    while installing (turn it back on after).
> 5. Controls: left stick to move, ATTACK (hold or tap), SPECIAL + a direction, SUPER when the bar glows.
>    Double-tap a direction to dash.
> Please tell me: was it fun? What confused you? Did anything look broken or slow? Which fighter did you like?

## What to ask (keep it short)
1. How long did you play, and would you play again?
2. Did you understand the controls without help? What was confusing?
3. Your favourite and least favourite fighter, and why?
4. Did anything look broken, slow or cut off on your screen? (Phone model, please.)
5. Anything that felt unfair or annoying?

A Google Form with these five questions makes the answers easy to compare.
