# Plan for 0.8.0: permits, radio, weak PCs

Agreed with the owner on 2026-12-30. Requirements live in [TASK.md](../TASK.md) (it wins if they differ); this file has
the details, the order of work and what is still open. **(D)** = Claude's proposal, not confirmed by the owner yet.

Not in 0.8.0: depot upgrades (engine, tank, armour), payment refusals, retirement by choice. They stay in milestone 3.

## 1. FPS counter and weak PCs

- F3 shows / hides a small text at the top edge, just left of the mirror: FPS, frame time in ms, quality level. Also in the menu.
- Target: 30 FPS on the owner's older PC, which now runs at about 20 on Low. May be given up on Low: glow, number of cars,
  small details, view distance, resolution. Never: the smog, the obstacles and the rules.
- Way of working: small test builds, one group of savings each; the owner reads F3 in the same four places
  (home exit in the smog, the Lanes, the Crown, the suburbs) **(D)**.
- First find out whether the graphics card or the processor is the limit: fewer pixels don't help a slow processor.
- Needed from the owner: processor, graphics card, memory, screen size.

## 2. Permits

| | Smog Permit | Crown Permit |
|---|---|---|
| Price | Free after 20 completed rides, or $2,000 before that | $5,000, on sale after 20 completed rides |
| Brings | The sonar, and rides that start or end in the smog (x2.0) | Rides that start or end in the Crown (x2.2), no more toll |
| Without it | Fly there freely, blind; no smog rides | Fly there and pay the toll; no Crown rides |
| Where | Fitted at the leasing depot, floor 400; a phone message says when it's ready | The same |

- **Auto-sonar:** $2,000 at the depot, needs the Smog Permit. Pings by itself in the smog; can be switched off **(D)**.
- 20 rides is about 4 game days. Early income drops, because no x2.0 or x2.2 rides come before the permits: check with the
  test players before changing any price.
- Careers from before 0.8.0: Smog Permit free, Crown Permit to buy.
- Speed cameras and double fines in the Crown stay **(D)**.
- A totalled car doesn't lose permits, sonar or auto-sonar **(D)**.
- The tutorial keeps its sonar lesson: the training car has the permit **(D)**. Creative careers start with both permits **(D)**.
- Until the permit the HUD shows no sonar gauge, and R says where to get one **(D)**.
- Built on 2026-12-30, needs the owner's playtest: the counter in the depot's hall (stop, G), Navi leads there with 4 (pad: L3),
  Farewell counts the rides up to the permits, R held switches the auto-sonar **(D)**.

## 3. Phone

- Tab opens the phone, always on Farewell, then goes to the next app; Shift+Tab = the one before; X closes it (owner, 2027-01-01).
- Gamepad: D-pad up opens and closes; held, with left / right, it switches apps.
- Apps, in this order (owner, 2027-01-01): Farewell, Navi, Messages (what the leasing company writes stays there; owner, 2026-12-30), SMOGBANK, and the new media app. How to play and the tutorial must show the new keys.

## 4. Media app

**Built 2026-12-30, playtested and passed by the owner the same day (slider starts at 50 %):** the phone app, three stations with zones and noise, taste (patience and tip, up to 10 % each), Radio
Palace calming the driver, volume slider, saving. The four radio cuts passed (owner, 2026-12-30) and are in the game.
**Controls and scanner (owner, 2026-12-30), as on a car receiver:** Diamond Station 106.6 MHz and Rich FM 90.4 MHz are the assigned channels (1 / 2).
The scanner has no key of its own: left / right held = auto scan until it catches anything but noise (a channel or a far-off mumbling station), where it stays; a tap =
one step by hand. The mumbling and the static passed and are in assets/audio/music.
**Names (owner, 2026-12-30): Diamond Station and Rich FM**, the same in all three languages. A web search (not a legal check) found no station or trademark
with exactly these names; nearest: Diamond Radio UK, Diamond FM (dead US mark), Rich Radio (Ghana, Darlington). Dropped: "Crown Channel" (US application, 2020), "Radio Palace" (real, Greece),
"Luxury FM" (too close to Lux FM, Ukraine).

| Source | Where it works | What's on it |
|---|---|---|
| **Diamond Station** | Lanes and Crown | Absurd or annoying news, adverts, dark synthwave and gritty breakbeat (instrumental) |
| **Rich FM** | Suburbs | Jazz and orchestral music, posh news about local rich people, no adverts |
| **Scanner** | Everywhere, smog and sea too | White and brown noise, muffled police chatter, distant distorted voices about the bad economy and corrupt government, as if partisan or from abroad |
| **MP3s** | Everywhere | Songs awarded by the leasing company |

- Free from the start. The player switches stations by hand; at the edge of its zone a station sinks into white noise. No station in the smog or over the sea.
- Scanner: now and then the police chatter is real, heard when a patrol is close.
- First pool (bigger since the owner asked for much more, 2026-12-30): Diamond Station 16 news, 12 adverts, 3 jingles; Rich FM 10 news, 3 jingles; texts written and edited by the owner
  (rows NEWS_, AD_, JINGLE_ + CROWN / PALACE in strings.csv, page export/radio_texts.html). The scanner's police talk (8, SCAN_POLICE_) and the passengers' lines about the radio (PAX_<TYPE>_RADIO_<STATION>) are written and in the game. In English, Ukrainian and Russian.
- News comes as a bulletin (owner, 2026-12-30): an opening line ("The main news of this hour!"), two pieces and a closing line ("That was the news") over news music of its own, different on each station.
- Music dips under any voice; news and adverts wait until a conversation is over. The radio stays on between rides and after loading.
- Every spoken item has a subtitle, in a colour of its own **(D)**. Radio gets its own volume slider **(D)**.

**MP3 awards.** The story: the fare you see is your 10 %, the company keeps 90 %. A song when the fares you've earned reach
$5,000, $10,000, $25,000, $50,000 and $75,000 (owner, 2026-12-30), with a proud message ("You made us $50,000!" at $5,000). Money itself doesn't change. Tips don't count **(D)**.
Every car totalled takes $1,000 off that sum ($10,000 of what the company made), paid off or not; a song already given stays (owner, 2027-01-01).
The sixth song comes at the win, not from fares: it plays over the beach ending and then joins the MP3s; one for a male driver, one for a female (owner, 2026-12-30).

Built 2026-12-30: radio.gd `AWARDS` / `_awards`, key 4 (pad: D-pad down after the channels), < / > = another song; careers already past a sum get theirs one by one.
The win song plays over the end screen (no beach scene yet). The owner re-made Rusty Workhorse Taxi without the car name (2026-12-30). Passengers' lines: PAX_<TYPE>_RADIO_MP3_1.

**Songs picked by the owner** (2026-12-30; ElevenLabs, English lyrics; copies in export/music, not in git; order and places by the owner, $ = earned in fares):

| Song | Style | Length | Place |
|---|---|---|---|
| Rusty Workhorse Taxi | Country ballad to an old taxi as if to a horse | 3:00 | Award 1, at $5,000 |
| Thanks to the Skyline | Crooner with orchestra, in love with megapolis life | 3:00 | Award 2, at $10,000 |
| Iron Signal | 90s industrial techno with rap | 3:00 | Award 3, at $25,000 |
| Salt Air Luxury | R&B: rich, by the sea, cares only about a funny little dog | 3:30 | Award 4, at $50,000 |
| Great Big Town | Crooner again, slower and grander | 3:00 | Award 5, at $75,000 |
| Empty Heart, Heavy Hands | Slow rock: a self-made man from the suburbs, rich and empty at heart | 3:30 | At the win, male driver |
| Tailored Coat | Slow rock: the same story about a woman | 3:30 | At the win, female driver |
| Secrets in the Smog | Dark jazz with flute solos, no words | 3:00 | Rich FM |
| Noir jazz (export/trailer/music/noir_jazz.mp3) | The trailer's music | 3:12 | Rich FM |
| Orchestral (trailer/music/orchestral.mp3) | Trailer candidate: low strings, big drums, brass | 3:12 | Rich FM |
| Dark synthwave (trailer/music/synthwave.mp3) | Trailer candidate: analog bass, neon lead synth | 3:12 | Diamond Station 1 |
| Gritty breakbeat (trailer/music/breakbeat.mp3) | Trailer candidate: distorted bass, clattering metal | 3:12 | Diamond Station 2 |

Not picked: Secrets In The Smog (the calmer version), Rusty Taxi Horse, Hard Machine, Best Life By The Sea, and four Ukrainian garden raps.
The four trailer tracks follow a trailer (quiet start, loud chase, sudden stop, final hit): make a radio cut of each and let the owner hear it first.

**Reactions.** Right music: patience drains slower and the tip grows; wrong music: the opposite; at most about 10 %, one line about it per ride.

| Passenger | Diamond Station | Rich FM | MP3 | Scanner |
|---|---|---|---|---|
| Couple who asked for no music | Hates it, until it's off | Hates it, until it's off | Hates it, until it's off | Hates it, until it's off |
| Other couples | Annoyed | (D) no effect | (D) no effect | (D) annoyed |
| Old-Timer | Enjoys it | (D) enjoys it | (D) amused | (D) no effect |
| Worker | Doesn't mind | (D) no effect | (D) amused | (D) no effect |
| Exec, Tourist | (D) annoyed | (D) enjoys it | (D) amused | (D) annoyed |
| Crown Resident | (D) annoyed | (D) enjoys it | (D) annoyed | (D) annoyed |
| Partier, Streamer | (D) annoyed | (D) no effect | (D) amused | (D) amused |
| Shady Client | (D) no effect | (D) no effect | (D) no effect | (D) nervous: annoyed |
| Android | (D) no effect | (D) no effect | (D) no effect | (D) no effect |

**The driver.** Rich FM slowly calms, Diamond Station's adverts slowly annoy, an MP3 gives a small lift.

**Lines that would become untrue:** SELF_CRUISE_4 "I should get a radio" is no longer said (self_talk.gd); it could be rewritten. The couple's "no music,
please" (PAX_COUPLE_BOARD_3) is one of their three hellos and marks the no-music couple.

**Rights:** music made on the owner's personal ElevenLabs Pro plan may go into an indie game within that plan's revenue limits. Log each
track in LICENSES.md; the Steam AI declaration must name in-game music and radio voices.

## Order of work

1. F3 counter and the first test build; more test builds alongside the rest.
2. Phone keys, then the permits, auto-sonar and depot screen; test players for the balance.
3. Media app with the existing music, zones, noise and reactions, no speech yet.
4. News, adverts, scanner and reaction lines: texts, the owner's edit, then takes and listening pages.
5. MP3 awards, once the songs are picked.

## Still open

| # | Question |
|---|---|
| 1 | The older PC's processor, graphics card, memory and screen size |
| 3 | The owner's yes or no to every (D) above |
