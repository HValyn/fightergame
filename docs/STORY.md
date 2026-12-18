# Story mode: "The Grand Mela" (draft 2, 2026-12-15; built the same day)

**In the game (2026-12-15).** The text the game shows is `godot/data/story/story.json` (a few "after" lines were
given a speaker there); this file is the design. Ending texts: only panel 1 changed, and needs no new picture
(each ending shows one painting, on its last panel).

**User's decisions (2026-12-15):** story mode **replaces the arcade ladder**. The six are not rivals, each is the
hero of their own story, but they fight each other **because of one villain**. Every story: fights 1–5 against the
other five heroes, then **the Champion** (a bonus fight framed as saving a friend), then **the Boss**. Story dialogue
before each fight. The stories are **interwoven**: the same events, seen from each hero's side.

Nothing is built yet. Draft 1 (six separate villains, side-scrolling walks) is in git history.


**In the code:** `scripts/view/story.gd` reads `data/story/story.json`; `ArcadeRun.for_story()` = the five other
heroes in round-robin order, then Pahar, then Jalal; `DialogueScreen` shows the lines; main.gd wires intro -> ladder
-> lines -> VS -> fight -> lines after. A meeting is written once and shown in both heroes' stories. Jalal and Pahar
are story-only (not in `data/roster.json`); their frame data started as Hamza's and Bashir's, so the balance table
is unaffected. Screenshots: `--screen=story --p1=ID --fight=N` (0 = intro), `--screen=epilogue`.

## The villain and his champion
**Seth Jalal** ("Jalal Sahib" on his own TV channel). A smiling tycoon who owns a little of everything: a string
factory, a builder, a finance company, a fight show, a seafood company, and the country's biggest TV channel. He
has organised **the Grand Mela**, a televised fighting tournament that tours the country, and he needs six famous,
honest local heroes in it because honest heroes are good for ratings. He gets them the way he gets everything: he
finds what each one loves and holds it hostage.
- Fights with: a gold-topped cane, a camera drone that blinds with a flash, and a lot of talking. Faster than he looks.
- Design: neat, expensive and covered (waistcoat over kameez, shawl, sunglasses), silver hair, never sweats.

**Pahar, "the Mountain"** (his champion). A huge, quiet hired fighter, bigger than Bashir, who has never lost
and has never been asked why he fights. He carries a **gurz** (a champion's mace) and the mela's champion sash.
In every story he is the bonus fight: he has the hero's friend down, and the hero steps in. Beaten, he lays the
gurz down and walks away from Jalal for good (in the epilogue he is training at Bashir's akhara).
- Fights with: the gurz, armour on everything, a ground-shaking slam. Slow.

**Rule kept from draft 1:** Jalal is one greedy man, not a group: no province, sect, party, army or police is the
villain, and none of his businesses is a real company.

## What Jalal holds over each hero (why they enter)
| Hero | What Jalal has | His promise |
|---|---|---|
| **Hamza** (Lahore) | His factory makes the glass-coated kite string that keeps Basant banned | "Win, and I'll shut the factory. Basant comes back." |
| **Bashir** (Gujranwala) | Jalal Builders hold the akhara's land papers; a marriage hall is planned | "Win, and the papers are yours." |
| **Ali** (Quetta) | His best student Zara signed a contract with Jalal's fight show | "Win, and her contract is torn up." |
| **Sana** (Karachi) | Jalal Finance repossessed her bike, and a hundred other riders', on a technicality | "Win, and every bike goes back." |
| **Palwasha** (Peshawar) | Her old club's stolen trophies are in his private collection; one of them **is** the mela trophy | "Win, and you can carry it home." |
| **Mahnaz** (Gwadar) | His trawler fishes the bay at night and dumps nets on the turtle beach | "Win, and the trawler leaves." |

Each hero thinks they are the only one with a reason. Finding out that **everyone** has one is the story.

## The tournament: one schedule for all six stories
The mela is a round-robin: 5 rounds of 3 fights, everyone fights everyone once, touring the six heroes' cities.
Because the schedule is shared, a fight in Hamza's story is the same fight in Bashir's, with the same words. Each
of the 15 meetings is written **once** and shown in both stories.

| Round | Fights (stage) |
|---|---|
| 1 | **Hamza–Bashir** (Lahore rooftop), **Sana–Mahnaz** (Karachi street), **Ali–Palwasha** (Hanna Lake) |
| 2 | Hamza–Ali (Karachi street), Bashir–Sana (Karachi street), Palwasha–Mahnaz (Gwadar coast) |
| 3 | Hamza–Sana (Gwadar coast), Bashir–Palwasha (Gujranwala akhara), Ali–Mahnaz (Gwadar coast) |
| 4 | Hamza–Palwasha (Peshawar bazaar), Bashir–Mahnaz (Gujranwala akhara), Ali–Sana (Peshawar bazaar) |
| 5 | Hamza–Mahnaz (Hanna Lake), Bashir–Ali (Lahore rooftop), Palwasha–Sana (Karachi street) |
| Finale | the Champion, then the Boss (Jalal's TV studio, a new stage) |

Each fight is on one of the six home stages: the tour goes where the heroes live. Only the finale needs a new
painting: Jalal's TV studio arena.

**How the story moves across the rounds** (every story passes through the same beats):
- **Round 1, friends.** The three friend pairs meet first, by a mix-up, and become friends (Hamza & Bashir, Sana &
  Mahnaz, Ali & Palwasha).
- **Rounds 2–3, suspicion.** Honest fights between people who respect each other. Each finds out the other also
  "has a deal" with Jalal, but nobody says what.
- **Round 4, proof.** Palwasha recognises the mela trophy as her club's. Mahnaz sees the trawler's name on Jalal's
  boat. Sana finds every bike's finance papers say Jalal. They pass it on.
- **Round 5, decision.** They still fight (the rules are the rules, and they want to know who's best), but they
  agree: whoever wins, nobody takes Jalal's deal alone.
- **Finale.** Jalal says the winner gets **one** wish, not six. The six refuse. Pahar is sent in; the hero steps in
  to save their friend. Then Jalal himself.
- **Endings:** each hero's own ending (`godot/data/endings/`). Panel 1 changes from "lifts the mela trophy" to the
  finale's last moment; panels 2–4 stay.
- **Epilogue** (after all six stories): Basant on a Lahore rooftop, all six and Pahar. Each of them is sure they
  were the one who saved their friend from Pahar. Nok jhok to the end.

## The dialogue

Format: who speaks, then the line. Before each fight; one line after it from the loser (the story shows the
loser's line for whichever side lost, so both are written). Kept short: 2–4 lines before, 1 after.

### Intros (one per story, before fight 1)
- **Hamza:** *(a rooftop, a kite falls with glittering string)* HAMZA: "Glass again. Somebody's still making it."
  / TV: "Jalal Sahib's Grand Mela! Six heroes, one prize!" / JALAL *(on the phone)*: "Win my mela, Hamza, and I'll
  close the factory myself. Lose, and the sky stays shut."
- **Bashir:** *(the akhara, men with measuring tape)* BASHIR: "This clay was my ustad's." / JALAL: "And the papers
  are mine. Win the mela, Pehlwan, and I'll give them to you. A gift."
- **Ali:** *(the dojo, an empty mat)* ALI: "Zara hasn't come for three weeks." / JALAL *(on TV, Zara in the ring
  behind him)*: "She's a star now, Ustad. Win my mela and you can have her contract. Tear it up yourself."
- **Sana:** *(a tow truck takes her bike)* SANA: "One payment left! ONE!" / JALAL *(a voice message)*: "Fine
  print, beti. Win my mela and every rider in Karachi gets their bike back."
- **Palwasha:** *(the club, an empty trophy cabinet)* PALWASHA: "Forty years of trophies. Gone in a night." / *(on
  TV, Jalal lifts the mela trophy)* PALWASHA: "...That's ours." / JALAL: "Win it, then."
- **Mahnaz:** *(the turtle beach at dawn, a turtle in a net)* MAHNAZ: "Easy. Easy, little one." *(a trawler on the
  horizon, JALAL SEAFOODS on its side)* / JALAL: "Win my mela and the boat goes elsewhere. Your turtles' choice."

### Round 1: the friend pairs (a mix-up each)
**Hamza – Bashir** (Lahore rooftop)
- BASHIR: "You! The skinny one with the stick. They said a thief runs on these roofs."
- HAMZA: "Chacha, I'm in the mela. Same as you."
- BASHIR: "Then show me what Lahore feeds its boys."
- *After.* Bashir lost: "Ha! You don't stand still long enough to be caught. Come to my akhara. I'll fix that." /
  Hamza lost: "Okay, okay! Put me down! ...Teach me that lift?"

**Sana – Mahnaz** (Karachi street)
- SANA: "Nice bike. Funny thing, it looks like mine. Repainted."
- MAHNAZ: "I bought it yesterday. I have a receipt."
- SANA: "And I have the dent from the day I hit a goat. Left side. Look."
- *After.* Mahnaz lost: "...There's a dent. Keep it, and give me a lift to the exam hall?" / Sana lost: "Fine, ride
  it. But we're finding who sold it to you. Together."

**Ali – Palwasha** (Hanna Lake)
- PALWASHA: "You were following a van at dawn. Kids inside. Explain."
- ALI: "That van belongs to the fight show that took my student. I was following it."
- PALWASHA: "Everyone says that. Show me."
- *After.* Palwasha lost: "You fight like a teacher. Fine. My hotel is next to their gym; I'll watch the van." /
  Ali lost: "You fight like a teacher too. Watch the van with me?"

### Round 2
**Hamza – Ali** (Karachi street)
- HAMZA: "Sensei! Big fan. Can I win anyway?"
- ALI: "Bow first. Then you may try."
- *After.* Hamza lost: "You're so calm it's annoying." / Ali lost: "Too fast. Who taught you?" HAMZA: "Rooftops."

**Bashir – Sana** (Karachi street)
- SANA: "Pehlwan-ji, you're on my delivery route."
- BASHIR: "Then deliver yourself to the clay, beti."
- *After.* Bashir lost: "Like fighting a mosquito with a motorbike." / Sana lost: "Okay, you're a wall. A nice wall."

**Palwasha – Mahnaz** (Gwadar coast)
- MAHNAZ: "You keep looking at the trophy on the TV."
- PALWASHA: "It looks like one I used to polish. You keep looking at the sea."
- MAHNAZ: "There's a boat out there I don't like."
- *After.* Either: "After the mela, we talk. Properly."

### Round 3
**Hamza – Sana** (Gwadar coast)
- SANA: "Lahori. My rider friend got cut by kite string once. Glass string."
- HAMZA: "That's why I'm here. The factory that makes it, the man who owns it is..."
- SANA: "...Don't tell me. Fight first."
- *After.* Either: "Jalal. It's Jalal, isn't it." / "Everything is Jalal."

**Bashir – Palwasha** (Gujranwala akhara)
- PALWASHA: "Your akhara is beautiful. Why is there a builder's sign on it?"
- BASHIR: "Why is your face sad when the trophy is on TV?"
- PALWASHA: "...Fight."
- *After.* Bashir lost: "Strong arms. Strong heart. Your trophy, it's yours, isn't it?" / Palwasha lost: "You never
  flinch. I need some of that."

**Ali – Mahnaz** (Gwadar coast)
- MAHNAZ: "You don't attack until I move."
- ALI: "Neither do you."
- MAHNAZ: "Then this will be a long fight."
- *After.* Either: "Your student. Zara. She's on Jalal's show." / "And your turtles are on Jalal's nets."

### Round 4
**Hamza – Palwasha** (Peshawar bazaar)
- PALWASHA: "Hamza. I need you to see something. That trophy has our club's crest under the gold paint."
- HAMZA: "Then he's buying us with our own things."
- PALWASHA: "Fight me first. I need to hit something."
- *After.* Either: "Tell the others. All of them."

**Bashir – Mahnaz** (Gujranwala akhara)
- MAHNAZ: "The trawler has a name painted over. Under it: Jalal Seafoods."
- BASHIR: "And my land papers say Jalal Builders. Hm."
- BASHIR: "We'll fight. Then we'll talk to the others."
- *After.* Either: "Six of us. One Jalal."

**Ali – Sana** (Peshawar bazaar)
- SANA: "Every repossessed bike in Karachi. The finance company is Jalal Finance."
- ALI: "Zara's contract is Jalal Sports."
- SANA: "So we're all fighting for the same man."
- ALI: "No. We're fighting each other. For our own people. Let's do it properly."
- *After.* Either: "After the final, nobody takes his deal alone."

### Round 5
**Hamza – Mahnaz** (Hanna Lake)
- HAMZA: "Last round. Whoever wins the mela..."
- MAHNAZ: "...asks for all six. Not one."
- *After.* Either: "Deal."

**Bashir – Ali** (Lahore rooftop)
- ALI: "Pehlwan-ji. The calm before."
- BASHIR: "Ustad-ji. Let's give them a good last show."
- *After.* Either: (they bow to each other; no words)

**Palwasha – Sana** (Karachi street)
- SANA: "If you win, you ask for my bikes too?"
- PALWASHA: "Every bike. Every trophy. Every turtle."
- *After.* Either: "Good game."

### Finale: the Champion (fight 6, different for each hero: saving the friend)
Jalal, on stage: "Congratulations! The winner gets... one wish. One. Choose carefully." The six say no.
"Pahar."
- **Hamza** saves **Bashir:** Pahar has Bashir on his knees. HAMZA: "Oi, Mountain! Over here! ...Bigger up close."
- **Bashir** saves **Hamza:** Pahar has Hamza by the collar. BASHIR: "Put the boy down. Fight a pehlwan."
- **Sana** saves **Mahnaz:** Pahar brings the gurz down at Mahnaz. SANA *(sliding in)*: "Excuse me. Delivery."
- **Mahnaz** saves **Sana:** Sana is down. MAHNAZ: "Breathe, Sana. My turn."
- **Ali** saves **Palwasha:** ALI: "Palwasha, step back. He's slow. I'm not in a hurry."
- **Palwasha** saves **Ali:** PALWASHA: "Sensei, rest. I'll keep him running."
- *After* (all stories): PAHAR *(lays the gurz down)*: "...Nobody ever stood up for me like that." He walks off
  the stage.

### Finale: the Boss (fight 7)
JALAL: "Fine. I'll do it myself. I always do." *(he takes off his shawl)* Then one line for the hero:
- HAMZA: "This is for every rider your string ever cut."
- BASHIR: "My ustad said: never fight angry. Today, I'm not angry. I'm sure."
- ALI: "I'll teach you one lesson. Free."
- SANA: "You repossessed the wrong girl's bike."
- PALWASHA: "Patience, then all at once. Like a rally."
- MAHNAZ: "The tide always turns, Jalal Sahib."
- *After.* JALAL *(on his knees, the cameras still live)*: "...Turn them off. TURN THEM OFF!" The whole country has
  seen it. Then the hero's ending.

### Endings: new first panel (panels 2–4 unchanged)
- Hamza: the factory doors chained shut, the glass string burning in a barrel, Hamza on the roof as the city
  announces Basant is back.
- Bashir: Bashir tears the land papers in half in the clay, the boys cheering on the akhara wall.
- Ali: Zara rips up her contract herself, then bows to Ali.
- Sana: a hundred riders roll out of Jalal's lot, horns going, Sana in front.
- Palwasha: Palwasha scrapes the gold paint off the trophy and her club's crest shines through.
- Mahnaz: the trawler sails out of the bay at dawn, the fishermen's boats watching.

### Epilogue (after all six)
Spring, a Lahore rooftop, a sky full of yellow kites on cotton string. All six, and Pahar learning to fly a kite.
- BASHIR: "Of course, it was me who saved the boy from the Mountain."
- HAMZA: "You were on your knees, chacha!"
- SANA & MAHNAZ: "We saved each other." / "No, I saved you."
- ALI & PALWASHA *(at the same time)*: "I did."
- PAHAR: "...You all hit very hard."

## What this needs (production list)
Prompts (2026-12-15): Jalal, Pahar, the gurz and cane, and new portraits of all eight in
`tools/rig_art/prompts/STORY_PROMPTS.md` (from `story_cast.toml`, `rig_prompts.py story`); the studio stage and a
finale track in `docs/archive/PROMPTS_STAGES_MUSIC.md`.
Delivered and in the game 2026-12-15: the six new portraits, the studio stage (`jalal_studio`) and its track
(`stage_studio`, "Arena Showdown"), Jalal and Pahar (rigs, portraits, the cane and gurz).
- **Two new fighters:** Jalal and Pahar (reference, parts sheet, cut, rig; Pahar holds the gurz as a weapon). Small
  movesets of their own. Not playable (maybe Pahar unlocks after the epilogue).
- **One new stage:** Jalal's TV studio arena (lights, cameras, a crowd in the dark, his name in lights without
  readable words).
- **Story player** (replaces the arcade ladder in `scripts/view/arcade_run.gd`): the 7 fights of a story with the
  dialogue on the VS screen, the stage from the schedule, retry on a loss (no game over), the ending, and the
  epilogue once all six are done (saved in the save file).
- **Data:** `godot/data/story/` (the schedule, the 15 meetings, 6 intros, 6 champion and 6 boss lines, the epilogue).
- **Pictures:** 6 new first ending panels, 1 epilogue picture, 6 intro pictures (optional; a portrait and the
  stage can stand in).
- English first; Urdu later.

## Open questions for the user
1. Names: Seth Jalal and Pahar, are they right? (Any real person with those names who'd be a problem?)
2. Does anything in the dialogue read wrong for a Pakistani family?
3. Pahar unlockable as a seventh playable fighter after the epilogue, yes or no?
