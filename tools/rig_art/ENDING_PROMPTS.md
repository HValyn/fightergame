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

## Ali Changezi (`ali_1.png` ... `ali_4.png`)

Attach Ali's `reference.jpg`. Show the Hazara community of Quetta warmly and ordinarily: everyday life, no conflict.

1. `ali_1.png`: Night at a crowded festival (mela) ground, strings of warm bulbs, a ring of people. Ali (calm young
   karate instructor, short black hair, white karate gi top with a black belt, dark jeans, grey hoodie tied at the
   waist, taped fists, bare feet) bows formally to a tired opponent in the ring; a simple brass trophy waits on a
   table behind him. Respectful, quiet moment.
2. `ali_2.png`: A modest karate dojo in Quetta with a painted sign over the door and mountains behind the street.
   A long line of excited children and parents waits outside; Ali stands at the door with a clipboard, smiling,
   overwhelmed. Clear daylight.
3. `ali_3.png`: Inside the dojo, a class of girls and boys in white gis on blue mats, punching in unison and
   shouting (kiai), Ali walking between the rows correcting a girl's stance. Light through high windows, energy.
4. `ali_4.png`: A winter sports hall at a national karate championship, snow-capped Chiltan mountain visible through
   tall windows. Twelve students in white gis with medals bow to Ali, who bows back. Proud, emotional, the
   warmest image of the set.
