# Prompts: new stages and music (2026-12-15)

Save what comes back in `inbox/<who>/<date>/` as usual; Claude imports it (`tools/stages/import_stage.py`,
`tools/audio/import_music.py`). The game has three stages (Lahore rooftop, Karachi street, Gwadar coast) and one
recorded track (`basant`, Gemini). Karachi and Gwadar still play synthesized placeholders. So: three new stages, one for
each fighter who has no home stage yet, and six tracks.

## Stages (3)

Ask the same model that made the Lahore rooftop (Gemini), so the paintings match. One stage per prompt. Paste the
**common part** first, then the stage's own paragraph.

**Common part:**

> Background painting for a 2D side-view fighting game, wide 16:9 landscape, at least 2400 px wide. Hand-painted
> illustration with clean outlines, warm, soft and slightly muted colours so the fighters stand out in front, gentle
> light, no harsh contrast. Strict side view, like a theatre stage: the camera looks straight at a flat, open floor that
> runs across the whole picture, its front edge in the bottom fifth of the image. The floor is completely empty and
> flat from left to right: nothing stands on it, no objects, no people, no animals, no shadows of things off-screen.
> Background people only far away and small. Contemporary Pakistan, grounded and respectful. No text, no signs with
> readable words, no logos, no watermark, no frame.

**1. Gujranwala akhara (Bashir's stage):**

> A traditional Punjabi wrestling akhara at sunrise on the edge of Gujranwala: the floor is a wide pit of smooth, raked
> red-brown clay. Behind it a low whitewashed mud-brick wall with a small green-and-white shrine niche and oil lamps,
> wooden mugdar clubs and a rope hanging on wooden pegs along the wall, a huge old peepal tree spreading over the right
> side, morning mist, pigeons on the wall, mustard fields and a brick-kiln chimney far away, a few spectators sitting on
> the wall in the distance, golden early light.

**2. Hanna Lake, Quetta (Ali's stage):**

> A wide flat stone terrace on the shore of Hanna Lake near Quetta in late afternoon: the floor is old, flat grey stone
> paving. Behind it a low stone railing, the turquoise lake, and bare brown and ochre Chiltan mountains with sharp
> ridges and a little snow on the top under a clear pale sky, a few colourful paddle boats far out on the water, a small
> tea stall with a striped awning far to the left, dry juniper bushes on the slopes, cool clean light.

**3. Qissa Khwani Bazaar, Peshawar (Palwasha's stage):**

> The old Qissa Khwani bazaar street in Peshawar at dusk: the floor is a flat, worn brick-paved street. Behind it a row of
> tall old wooden-balconied houses with carved shutters, chai and dry-fruit shops with brass samovars and stacked cups,
> strings of warm yellow bulbs and a few hanging lanterns, a green-and-white squash-club poster shape with no words on
> one wall, pigeons on the balconies, a minaret far behind, a deep orange and violet evening sky.

## Story mode stage: Jalal's TV studio (added 2026-12-15, `docs/STORY.md`)

The finale (Pahar, then Seth Jalal). Paste the **common part** above first, then:

> The final of a glamorous televised fighting tournament, inside a huge dark TV studio at night: the floor is a wide,
> flat, polished black stage with a thin gold edge along its front. Behind it a giant curved wall of glowing screens
> showing only abstract gold and deep-blue patterns and a large gold crest of two crossed kite strings (no letters),
> rows of bright stage lights and spotlights on a metal rig high above, two big studio cameras on cranes far to the
> left and right, a dark audience in tiered seats in the back, small and lit only by the glow of their phones, haze in
> the light beams, a few gold paper streamers in the air high up. Rich, a little cold and showy, gold and deep blue.

Save in `inbox/<who>/<date>/`; it becomes `jalal_studio` (`tools/stages/import_stage.py`).

## Music (6 + 1)

Ask the music model that made `basant`. Paste the **common part** first, then the track's own paragraph.

**Common part:**

> Instrumental music for a 2D fighting game, 100 to 120 seconds, no singing and no spoken words (short wordless shouts
> or claps are fine), energetic and fun, a steady beat all the way through so it can loop, a 16-bar main section that
> comes back near the end, no fade-out at the end, no long quiet intro, clean modern mix with punchy drums, Pakistani
> instruments leading.

1. **Karachi street (Sana; replaces the placeholder).** Fast and cheeky, around 140 BPM: Lyari street-band feel, Balochi
   benju lead, brass section stabs, dhol and a tight breakbeat, a motorbike-horn sample as a hook, bass guitar groove.
2. **Gwadar coast (Mahnaz; replaces the placeholder).** Rolling and calm but strong, around 120 BPM: Balochi suroz and
   benju, dohl drum in the swaying "lewa" rhythm, sea-wave and gull ambience underneath, deep bass, a rising build before
   the main section returns.
3. **Gujranwala akhara (Bashir).** Heavy and proud, around 125 BPM: big dhol and nagara, chimta and tumbi, Punjabi bhangra
   groove at half-time weight, crowd claps and wordless "hoy!" shouts on the downbeats.
4. **Hanna Lake, Quetta (Ali).** Focused and determined, around 128 BPM: Hazara dambura and rubab riffs, daf frame drum,
   steady 6/8 drive, wind on the mountains, a calm opening bar that snaps into the beat at once.
5. **Qissa Khwani, Peshawar (Palwasha).** Quick and sharp, around 135 BPM: Pashto rabab lead, mangay (clay pot) and
   tabla percussion in the fast attan rhythm, a squash-ball "pock" used as a rhythmic hit, bright and confident.
6. **Character select / menu.** Short loop, 45 to 60 seconds, around 110 BPM: light tabla and dhol groove, harmonium
   and flute melody, a kite-festival feeling, calm enough to sit under menus.
7. **Story finale: Jalal's studio (added 2026-12-15).** Big, tense and showy, around 145 BPM: a glossy TV-show fanfare
   played on brass and synth that turns dark, heavy dhol and nagara with a pounding four-on-the-floor kick, a
   sarangi or shehnai lead that sounds a little menacing, a slow heavy middle section with deep drums (the giant),
   then the full beat returns faster and brighter as if the heroes are winning, crowd roar under the loudest parts.

## About poses from image models

Not needed for poses: they are numbers in `godot/data/poses/<id>.json` that Claude writes and checks by eye with
`pose_gallery.gd`. The local image models will be useful after the friends' verdict on the new art. The new select
portraits and the arcade ending paintings must match the new designs, and those need the new reference images.

## App icon and itch.io cover (added 2026-12-15)

The icon today is a placeholder (`godot/icon.svg`). Ask Gemini (same style as the portraits). Claude cuts the
results into Android's launcher sizes (192 px, and the adaptive icon's 432 px foreground and background), the
512 px Google Play icon, and the desktop icon.

**Icon (make 3–4 and pick one; it must read at the size of a fingernail):**

> App icon for a 2D fighting game, square 1:1, 1024x1024. Hand-painted cel-shaded illustration with bold clean
> dark outlines and vivid colours inspired by Pakistani truck art. One big simple shape in the middle: a bright
> yellow diamond-shaped paper kite (patang) with a short tail, and crossed behind it a bamboo pole and a cricket
> bat, like a crest. Flat deep indigo background with a thin gold truck-art border of small flowers near the
> edge. Everything important stays inside the middle two thirds of the image (phones cut the corners round).
> High contrast, very few details, no text, no letters, no logo, no watermark, no people.

**Icon, variant with a face (if the kite looks too plain):**

> App icon for a 2D fighting game, square 1:1, 1024x1024, same style: the attached Hamza portrait's head and
> shoulders, big and centred, grinning, with a yellow kite flying behind his shoulder, flat deep indigo background,
> thin gold truck-art border near the edge. Everything important inside the middle two thirds. No text.

(Attach `godot/assets/portraits/hamza.jpg` for the variant.)

**itch.io cover (630x500, shown on the store grid):**

> Wide key art for a 2D fighting game, 4:3 landscape, at least 1890x1500. Hand-painted cel-shaded illustration,
> bold outlines, Pakistani truck-art colours. A Lahore rooftop at golden hour, the sky full of kites. Six fighters
> in a dynamic group pose, matching the attached portraits exactly (faces, clothes, weapons): a wiry young man
> with a bamboo kite pole, a huge wrestler with a wooden club, a karate teacher in a white gi, a young woman
> rider in a denim jacket with a cricket bat, a squash player in a black sports hijab with a racquet, and a
> Baloch woman in a teal dress with an oar. Leave the top quarter calm (the title goes there). No text, no logo.

(Attach the six portraits from `godot/assets/portraits/`.)
