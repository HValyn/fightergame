# Image requests, 2026-12-11 (2): one ending painting per fighter

Each fighter's arcade ending is 4 short panels of text (`godot/data/endings/<id>.json`). For the demo we ask for
**one painting per fighter**: the last, most hopeful moment of their story. It fills the screen on the last panel;
the earlier panels show the fighter's portrait. (More paintings per ending can come in a later update.)

**How:** Gemini, one chat, all six in a row. For each fighter **attach their portrait** (the picture you made
this morning, also in `godot/assets/portraits/<id>.jpg`) and paste the shared style block, then the fighter's
lines. Save them in `inbox/gemini/2026-12-11/endings/` (any file names; tell me which is whose if it isn't
obvious). I'll crop them in.

## Shared style block (paste first, every time)

> Wide 16:9 illustration, 2400x1350 or larger, for the ending of a family-friendly 2D fighting game set in modern
> Pakistan. Same illustrated style as the attached portrait: bold clean ink outlines, flat cel-shaded colours with
> one soft shadow tone, warm and hopeful. The person in the attached portrait appears in the scene with the same
> face, hair, skin tone, clothes and colours (don't change the outfit unless the lines below say so). Keep the
> bottom third of the image calm and simple (a line of text will sit over it): ground, water or soft background
> there, no faces. No text, no logos, no watermark.

## 1. Hamza (attach `portrait_hamza`)
> Wide shot from a rooftop in the Walled City of Lahore on a spring morning. Dozens of colourful kites, mostly
> yellow, fill the sky over old brick houses and domes. Hamza flies a kite with a group of children and old men
> around him, everyone looking up and smiling. The most joyful scene of his story.

## 2. Ali Changezi (attach `portrait_ali`)
> A winter sports hall at a national karate championship, the snow-capped Chiltan mountains visible through tall
> windows. Twelve of his students, girls and boys in white karate gis with medals round their necks, bow to Ali;
> he bows back. Proud and emotional.

## 3. Bashir Pehlwan (attach `portrait_bashir`)
> Late afternoon, golden light, a village akhara in Punjab: a square pit of soft reddish clay. Bashir sits on a
> charpai under a huge old peepal tree beside it, his wooden club resting against the tree, watching two young
> wrestlers grapple in the clay while village boys and a couple of girls cheer from the edge. Calm and warm.

## 4. Sana (attach `portrait_sana`)
> Sunset at Sea View beach, Karachi, the sky orange and pink over the Arabian Sea. Twenty women on motorbikes ride
> together along the seafront road, Sana in front with her truck-art helmet on, rickshaws pulled aside, people on
> the promenade waving. Wide and triumphant.

## 5. Palwasha (attach `portrait_palwasha`)
> An international squash final on a glass court in a big modern arena, bright lights, a packed crowd with a few
> green-and-white Pakistan flags. Palwasha in mid-swing hits the winning shot; in the front row a group of teenage
> girls in matching green tracksuits jump to their feet, cheering. No real players or brands.

## 6. Mahnaz (attach `portrait_mahnaz`)
> Underwater in clear turquoise sea off Gwadar, sunbeams from the surface. Mahnaz free-dives beside a large green
> sea turtle, wearing a long-sleeved dark blue swim top with a red and gold embroidered collar, curly hair tied up;
> above and behind her a girl of about twelve in a long-sleeved swim top follows her down, holding her breath.
> Peaceful and triumphant. (Here the clothes change: she is diving.)
