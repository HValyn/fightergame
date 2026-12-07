# Arcade ending images (Google Flow prompts)

Hand-written for now (one fighter at a time, docs/RELEASE_PLAN.md phase 2). Generate each image in **16:9**, then
save it as `godot/assets/endings/<file>.png` (any size, it's scaled; 1920x1080 is ideal). The text of each panel
is in `godot/data/endings/<fighter>.json`; the image should leave the **bottom third calm** (the text goes there).

Shared style for every ending image (paste before each prompt):

> Hand-painted cel-shaded illustration, bold clean dark outlines, simple two-tone shading, vivid colours with
> accents inspired by Pakistani truck art, contemporary Pakistan, grounded and respectful, cinematic wide shot,
> 16:9, no text, no watermark, no logos. The character must match the attached reference image exactly
> (face, hair, clothes).

Attach Hamza's `reference.jpg` (from `tools/rig_art/rig_raw/hamza/`) to every Hamza prompt so his look stays the same.

## Hamza (`hamza_1.png` ... `hamza_4.png`)

1. `hamza_1.png`: Night at a crowded festival (mela) in a dusty open ground in old Lahore, strings of warm bulbs,
   food stalls, a ring of cheering people. Hamza (young wiry man, messy black hair, faded black kurta, red cloth
   on his left forearm) stands in the middle of the ring, tired and grinning, a small cut over one eye, holding up
   a simple brass trophy. Camera low, looking up at him.
2. `hamza_2.png`: Daytime in a narrow bazaar of the Walled City of Lahore. Hamza carries a huge stack of plain white
   cotton kite-string spools (charkhi) in his arms, wobbling, grinning, as a shopkeeper stares in disbelief.
   Bright, funny, warm.
3. `hamza_3.png`: Inside a small, old kite-making workshop near an old city gate, sheets of coloured tissue paper and
   bamboo sticks everywhere. Two elderly kite makers with white beards, one laughing, show Hamza how to bend a
   bamboo spine. Soft afternoon light through a doorway.
4. `hamza_4.png`: Wide shot from a rooftop in the Walled City of Lahore on a spring morning, dozens of colourful kites
   (mostly yellow) filling the sky, old brick houses and domes in the distance. Hamza flies a kite with a group of
   children and old men around him, everyone looking up and smiling. The most joyful image of the set.
