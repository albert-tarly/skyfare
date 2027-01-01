# Skyfare: Neon Dispatch. Project requirements

What the game must be, what is decided, and what is still open. Last reviewed with the owner: 2026-12-30 (0.8.0).

**How this file is used**
- This file is the official version of the requirements. If Notion disagrees, this file wins.
- Notion ("Taxi 2049") keeps the dated decision history, the roadmap checklists and the playtest checklist.
- [CLAUDE.md](CLAUDE.md) says how the code works. [README.md](README.md) is the player guide. Exact balance numbers live
  in [scripts/economy.gd](scripts/economy.gd); numbers here are targets or reference values.
- When a requirement changes: edit it here, then add a dated line to the Notion decision log.

**Status words**

| Word | Meaning |
|---|---|
| Built | In the game. Much of it still needs the owner's playtest (section 12) |
| Partly | Some of it is in the game; the text says what's missing |
| Agreed | Decided by the owner, not built |
| Draft | An idea written down, details not confirmed by the owner |

## 1. Vision

You are a gig-economy flying-cab driver in a 600-floor smog megacity in 2049. Every morning the car lease is due, and
every passenger is a gamble. Save $100,000 and retire to the beach.

- **One-liner:** *Papers, Please* meets *Crazy Taxi* in a vertical megacity.
- **Genre:** driving sim with a survival economy and story events.
- **Tone:** dark comedy, a satire of gig work and star ratings.
- **Look:** retro mid-poly, neon, heavy fog.

**Pillars** (a feature that serves none of these should be questioned)
1. **Height is risk and reward.** Higher is richer and stricter; the smog below is dangerous and pays well.
2. **Survival pressure.** Lease, fuel, food, repairs and sleep compete for the same money and minutes.
3. **Funny, chaotic stories.** Passengers, police and events give players something to tell.
4. **A distinct retro look** that a tiny team can make and modest PCs can run.

**Closest competitor:** *Cloudpunk*. Skyfare differs through its survival economy, passenger types, police and chaos.

## 2. Release requirements

| Topic | Requirement |
|---|---|
| Type | Commercial release on Steam |
| First release | Early Access, then 1.0 |
| Date | Steam page shows Q3 2027 (owner, 2026-12-28; before that: no date until the demo is out). It can be changed on Steam |
| Price | Under $10 at Early Access |
| Systems at launch | Windows, Linux PC, macOS. Steam Deck is not a launch target |
| Languages | English, Ukrainian, Russian: all text and all voices |
| Team | The owner (direction, playtesting, taste) and Claude (code), a few hours a week |

**Platform status:** the Windows build works. The Linux build exists but has never run on a real Linux PC. macOS has no
build yet. The owner has a Mac to test on, but no paid Apple developer account, which signing needs.

### What each release contains

| | Early Access launch | During Early Access, up to 1.0 | After 1.0 |
|---|---|---|---|
| Gameplay | Everything built today, upgrades, Smog Permit with the sonar, Crown Permit, payment refusals, retire when you choose | Weather | Quick Shift, Free Fly, damage by car part |
| Story | Arc A, recurring characters on the phone, Hero ending | Arcs B and C, their endings | |
| Art | Original taxi model | More original models if artists join | |
| Music | Title theme, two radio stations with satirical news, a scanner and MP3s (0.8.0) | More stations | |

## 3. World

| Requirement | Status |
|---|---|
| The city is drawn to the horizon (~2 km), and towers have five facade styles, mixed; a setting turns the wall detail off for weaker computers (owner, 2026-12-28) | Built, needs playtest |
| A fictional megacity inspired by New York, with no real landmark buildings. One floor = 3.5 m | Built |
| **Smog**, floors 1-300: your own taxi is barely visible, full of obstacles, no police patrols | Built |
| **Lanes**, floors 300-550: main traffic, most stations, patrols | Built |
| **Crown**, floors 550-600: rich clients, airspace toll, speed cameras, double fines | Built |
| **Coast**, about 2.5 km south: suburbs, beach, sea, with a storm wall as the edge of the world | Built |
| Endless city made by code; the same place always looks the same | Built |
| A hard ceiling, so nobody skips the streets by flying over the rooftops | Built |
| Messy traffic: 6 vehicle types at mixed heights, some careless drivers who crash | Built |
| Day and night | Built |
| Weather, for example acid rain: less visibility, higher fares | Agreed, during Early Access |
| Derelict old-city landmarks deep in the smog | Agreed, with arc A |

**Do not undo without asking:** smog where nothing is visible, the dense obstacles in it, messy traffic. The taxi must
not be immune to the fog, and the smog must not become a layered cloud (both were tried and rejected).

## 4. The taxi and flying

| Requirement | Status |
|---|---|
| Arcade hover car that levels itself: weighty and fast forwards, snappy sideways and up/down | Built |
| Turns in 45° steps; two taps turn into the cross street | Built |
| Keyboard and gamepad both fully playable | Built |
| Chase camera plus rear-view mirror: corner inset (default), split screen or off. No full cockpit | Built |
| Sonar: a red ring that reveals surfaces through the smog; hard crashes damage it | Built; comes with the Smog Permit since 0.8.0 (section 6) |
| Visible damage: sparks, soot, cracks from 50 %, blood from 75 %; repairs clear it | Built |
| 100 % damage = totalled: $10,000 debt, paid $500 a day or any time in the bank app; new car at the leasing depot | Built |
| Crashing with a passenger on board: the leasing company fines you $100 per hard hit (at most 3 a ride); wrecking the car with them inside adds $1,000 to the debt (owner, 2026-12-25) | Built |
| Navigation line, next-turn hint, and the Navi phone app (fuel, food, sleep pods, home) | Built |
| Upgrades (below) | Agreed |

### Upgrades
- Sold and fitted at the **Fly-By-Night Leasing depot** on floor 400, so players have a reason to fly there.
- In 0.8.0: automatic sonar pings for $2,000 (needs the Smog Permit). Built, needs playtest. After 0.8.0: engine, fuel tank, armour, sonar range.
- Purpose: make day 10 play differently from day 1, and bring the career down to its target length (section 6).
- Draft extras: comfort interior (better tips), police scanner, paint.
- Open: prices, number of levels, and whether a totalled car loses its upgrades.

## 5. Career and modes

| Requirement | Status |
|---|---|
| **Career:** start with $5,000, goal $100,000 after debt | Built |
| One balanced Career difficulty. No Easy/Hard; players who want it easier use Creative | Built |
| A day lasts 15 real minutes | Built |
| You're fired after 3 missed leases in a row, or with a rating below 3.5 (a warning from 3.8 down). A manhunt arrest means jail | Built |
| New career: mode, driver, traits, contract | Built |
| Driver's look, clothes and voice are free choices. Gender never changes the rules | Built |
| One strength and one flaw | Built |
| Three career slots, autosave (each morning, after rides, at home, on exit), crash-safe files | Built |
| Leaving the game never gets you out of anything: the ride and its passenger, the offers, police stops, chases, arrests, a wreck, a tow and a paid station are saved and go on after loading (owner, 2026-12-26) | Built, needs playtest |
| The same passenger type never comes twice in a row (owner, 2026-12-26) | Built, needs playtest |
| Restart with the same driver (name, look, traits, creative rules) from the pause menu, the careers list and the end screen (owner, 2026-12-26) | Built, needs playtest |
| Career stats in the pause menu, the careers list and the end screen, counted from 0.7.3 on: rides, damage, repair costs, police, passengers, money (owner, 2026-12-28) | Built, needs playtest |
| Breathing at the window at home; "critical damage only" repair down to 40 % at the garage, the sonar left alone (owner, 2026-12-26) | Built, needs playtest |
| **Creative:** 12 rule switches, presets, starting money, editable during play | Built |
| **Tutorial:** 7 lessons with its own save (the fifth, messages and the radio: owner, 2027-01-01); the suburbs are closed in it | Built |
| Retire when you choose (below) | Agreed |

**Retirement.** Today the career ends the moment you have the money. Required: reaching the goal makes the beach ending
available, and the player decides when to take it, so unfinished stories can still be played. Open: where you choose to
retire (phone, home, or flying to the beach), and whether the lease and firing still apply after the goal (assumed yes).

**After 1.0:** Quick Shift (1-2 hour runs with random events) and Free Fly.

## 6. Economy

| Requirement | Status |
|---|---|
| Daily lease of $600 at 06:00 | Built |
| Fares by distance, with a bonus for the smog (x2.0), Crown (x2.2) and suburbs (x1.3), plus tips | Built |
| Fuel use rises with height, and climbing costs extra | Built |
| Crown toll of $1 per second without a permit | Built |
| Bank statement on the phone for every payment in and out | Built |
| A career of **25-35 game days, 6-9 hours** | Agreed. Now about 94 days (23 hours) for a good driver |
| Smog Permit, which brings the sonar (below) | Built, needs playtest (owner, 2026-12-30) |
| Crown Permit (below) | Built, needs playtest (owner, 2026-12-30) |

**Pacing target** (Draft): about $300-700 net per day early, $1,500 mid-career, $4,000 or more late.

**Balance rules**
- Including smog rides must beat avoiding them. Taking every ride blindly must be punished.
- Balance changes are checked with the simulator (`tools/econ_sim.gd`). It must first learn about fines, suburb fares,
  passenger types, upgrades and the two permits; it covers none of these yet.
- **A human-like test player** (owner, 2026-12-20; moved forward to now on 2026-12-27, because money is hard to raise even
  when driving accurately): `python tools/playtest.py`. A careful, an average and a careless driver play the real game with
  the real keys, slow reactions and mistakes, and report where the time and money go. First runs (2026-12-27, 12 days):
  about 5 rides a day, repairs eat most of the income, and even a driver who never crashes would need 50-65 days for
  $100,000 without upgrades. They still crash more than the owner does (24 % damage a ride against about 12 %).
  So fares went up 40 % and repairs down to $15 per 1 % (owner, 2026-12-27); the second runs keep $600-1,250 a day
  instead of losing about $1,000 (careful, careless) or keeping $800 (average), wreck debt not counted.
  The long run (2026-12-27, 14 careers, 100 days): net a day careful -$241, average +$328, careless +$1,353, but 192 wrecks
  ($10,000 of debt each, not counted); without crashes and police $100,000 takes 34-49 days. The careful one's result is
  distorted: a third of its damage comes from flying to the sleep pods badly. No price change until the bot flies better.

### Smog Permit
- As interesting a goal as the Crown Permit: one opens the bottom of the city, the other the top (owner, 2026-12-27).
- **The sonar comes with it**, and so do rides that start or end in the smog. Until then the taxi has no sonar.
- Free after 20 completed rides, or $2,000 before that (owner, 2026-12-30).
- Without it you fly in the smog freely but blind: home is on floor 203, and the smog stays the way to escape the police.
- Automatic sonar pings cost another $2,000 (owner, 2026-12-30).
- Careers from before 0.8.0 get this permit free.

### Crown Permit
- $5,000, on sale after 20 completed rides (owner, 2026-12-30; early draft: $8,000).
- Without it you can fly in the Crown and pay the toll, but you get no rides that start or end there.
- Buying it unlocks those rides and removes the toll.
- Consequence: the Crown Resident passenger only appears on Crown rides, so new players won't meet one before buying it. The owner sees this as a bonus for buying the permit.

Both are fitted at the Fly-By-Night Leasing depot; a phone message says when one is ready. Details: [docs/plan_0.8.0.md](docs/plan_0.8.0.md).

## 7. The driver's needs and home

| Requirement | Status |
|---|---|
| Fatigue, hunger and rage, each with a warning stage before it gets dangerous | Built |
| High fatigue degrades control (lag, wobble, micro-sleeps) before the blackout | Built |
| Rage: the driver shouts; holding a key to breathe calms them | Built |
| Fuel, food and sleep stations on rooftops and wall ledges | Built |
| Leasing depot = floors 400-401 inside the home tower, with a neon sign; neon-tube signs in the city; ledges, rooftop things and blinking red lamps on towers; suburb houses in different materials and colours; worn metal pads and escalator (owner, 2026-12-28) | Built, needs playtest |
| Detailed station scenes: the driver gets out and refuels with the hose; climbs into the sleep capsule; parks sideways and eats at a table (owner, 2026-12-24; reworked after the owner's notes 2026-12-26) | Built, waiting for the owner's look |
| Sleep at home (free), in a pod (paid) or nap in the air (police risk above the smog) | Built |
| Home: a small, dirty room on floor 203 in the smog, with bed, tea, fridge, TV and door. The clock runs there, hunger and fatigue at half speed (owner, 2026-12-20) | Built |
| The driver acts out needs in the mirror: hits the panel, yawns, rubs the belly, ducks in a crash | Agreed, later |

## 8. Passengers

| Requirement | Status |
|---|---|
| Farewell app offers a choice of rides and shows a name, never the passenger type | Built |
| Each passenger's own rating hints at their type (ranges overlap; Old-Timers highest, Partiers lowest); lower-rated rides pay more, up to +15 %, for their risk; shown on the ride card and in the app during the ride (owner, 2026-12-28) | Built, needs playtest |
| Pickups at wall pads, rooftops, mid-air platforms and suburb houses, with names and addresses | Built |
| Patience, pay, tips and stars that react to how you fly. On time = 4 stars, a third faster = 5, 3 only when late by well over half (owner, 2026-12-20). 3 stars or fewer = no tip, except a bonus promised on the screen: the Shady's tail, the Streamer's dare (owner, 2027-01-01) | Built |
| Passengers only say what is true for the ride (tips, stars, floors, the driver's rating). A hello that names a place sends a share of rides there: Exec "Paragon Tower, top floor", Crown resident "Halcyon Gallery, level 3" (Farewell shows the same name). The driver says the real rating 3.5-5.0 ("Don't ask" below), chat: cool 4.7+, mid, gross under 3.5 (owner, 2026-12-21) | Built, voiced (owner-reviewed takes in; ru Partier goodbye female: owner makes it by hand) |
| 10 types with their own rules, events and voiced dialogue in 3 languages | Built |
| Varied looks, skin tones, hair and clothes; same-sex couples and partners | Built |
| Boarding and leaving on the taxi's stairs; the scene can be skipped | Built |
| Every kind of cut-in scene (boarding, cab, stations, home, police, wreck) can be skipped always; skipping one asks: only these / all / just this time, with a "Don't ask again" box kept as its own setting (owner, 2026-12-27, 2026-12-29) | Built |
| Every type acts out its lines and has its own props | Partly: Streamer and Couple not started, Tourist awaits the owner's review |
| A real car that tails you on Shady rides | Draft. Today it's a speed or smog challenge |
| Single lines become short exchanges the driver answers | Draft: the owner leans towards it |
| Payment refusals (below) | Agreed |

**Types**

| Type | What makes the ride different |
|---|---|
| Exec | Impatient, tips for speed, a detour costs a star |
| Tourist | Patient, pays more for longer rides |
| Crown Resident | Smoothness: double tip for a perfect ride, none after a hard hit |
| Partier | Night only; may change destination, be sick, pay nothing or pay triple |
| Shady Client | Big cash, asks you to lose a tail, a fine if police see them |
| Arguing Couple | Patience drains whatever you do |
| Old-Timer | Very patient, pays little, five stars for a gentle ride |
| Android | Pays in vouchers, ignores bumps |
| Streamer | Asks for stunts in return for tips |
| Night-Shift Worker | Rarely tips; a calm ride lowers your rage |
| An accepted ride can be dropped on the way to the pickup (key 0) for $25, no star lost | Built |

**More types, later** (owner, 2026-12-20 and 2026-12-25; documented only, not before Early Access unless the owner says so)

| Type | Notes so far | Status |
|---|---|---|
| The Cinephile | Modelled on the owner's friend Lilya. Details (looks, lines, ride rules) come from the owner | Draft |
| Police officer | Off duty or on the way to a shift | Draft |
| Dog owner or dog handler | Needs a dog model that can board and sit | Draft |
| Parent with a child | Needs a child model and a second small seat pose | Draft |

- The Cinephile may only mention made-up films, actors and quotes (section 11, legal requirements).
- Ask Lilya before their name, looks or voice go into a build.
- Each new type needs its own rule, lines in 3 languages, voices, acting and props, like the 10 above.

Approved lines and voice decisions: [docs/voice_scripts_decisions.md](docs/voice_scripts_decisions.md).
Acting: [docs/passenger_acting_plan.md](docs/passenger_acting_plan.md).

### Payment refusals
When a passenger refuses to pay, the player picks one of three:
1. **Let it go.**
2. **Argue.** Traits affect the chance.
3. **Threaten with a weapon.** They may pay, or call the police. The weapon is **never fired**.

The same choice system should give the Arguing Couple's "pick a side" question a real answer; today it's random.
Open: how often refusals happen, what triggers them, the odds, and what the weapon looks like.

## 9. Police

| Requirement | Status |
|---|---|
| Sky Patrol in the Lanes, the Crown and low over the suburbs. No patrols in the smog | Built |
| Offences count only if a patrol sees them, except Crown speed cameras | Built |
| Stop: pay, bribe or drive off. The siren gives warning | Built |
| Chases with three levels; escape through the smog, out of sight or into the suburbs | Built |
| Busted = fines, impound and 10 hours lost. Busted in a manhunt = jail, career over | Built |
| The arrest timer keeps running while a passenger gets in or out (patience and the Crown toll wait) | Built |
| Short scenes for losing them, being arrested and being found napping | Built |
| Cruisers and traffic must not pass through each other | Known gap |

## 10. Story

Status: the three arcs are agreed and none is built. Names, cast and plot details below are **Draft**: they date from
the first weeks, the owner's vision has gained a lot of detail since, and the owner will review this section. Don't
build from it before that.

- **Antagonist:** the Farewell platform, which leases cars to drivers and rules them through ratings.
- **Delivery:** rides and phone messages from recurring characters, voiced like the rest of the game.
- **Draft cast:** MOTHER (Farewell's dispatcher AI), Mama Linh (noodle stall, knows everyone's secrets), Old Wu (dumpling
  barge at the smog's edge), Dex (rival driver), Officer Paz (the cop who keeps stopping you), the landlord bot.

| Arc | Draft plot | Release |
|---|---|---|
| **A. Falling Star** | A courier android with a stolen memory core crashes through your roof. Hand her over, flee with her, or help her to the end (Hero ending) | Early Access launch |
| **B. The Bounty** | Inspector Kade hires you to find a runaway synth. Wait in the car, sell the synth, or let it go (Bounty ending) | During Early Access |
| **C. Five Stars** | Prove that Farewell rigs the ratings and leak it (Rebellion ending) | During Early Access |

**Endings:** Beach, Fired and Jail are built. Hero, Bounty and Rebellion come with their arcs. Debt and Death are Draft.

## 11. Look, sound and quality

| Requirement | Status |
|---|---|
| An original taxi model before Early Access. It's the face of the game in the store | Agreed. Today it's a free-pack model |
| People, traffic and props may ship with the current free packs | Built |
| HUD: one fixed place per kind of information, one colour language | Built |
| Recorded sound effects; the smog muffles the world; separate volume sliders | Built |
| Second sound pass: coast, neon buzz, moments such as winning or being fired | Agreed |
| Title theme | Agreed |
| Media app on the phone: a Lanes and Crown station with absurd news and adverts, a suburb station with jazz and posh news, a scanner that works everywhere, and MP3s awarded by the leasing company. No stations in the smog or over the sea. Free from the start (owner, 2026-12-30) | Agreed for 0.8.0, [details](docs/plan_0.8.0.md) |
| Music slightly changes passengers' patience and tips, and the driver's rage (owner, 2026-12-30) | Built for music (at most 10 %), needs playtest; adverts and MP3s to come |
| Phone: Tab opens it (on Farewell) and goes to the next app, Shift+Tab to the one before, X closes it; folded = app icons with red badges (owner, 2027-01-01). Shift+Tab is also the Steam overlay's own key: settle before the Steam build | Built, needs playtest |
| F3 shows FPS, frame time and quality level (owner, 2026-12-30) | Agreed for 0.8.0 |
| AI voices (ElevenLabs) for everyone, story characters included; the older gibberish-voice idea is dropped | Built, except the story cast |
| Every spoken line has a subtitle | Built |
| Remappable keys, reduced camera shake, field of view, colour-blind check | Draft. Needed by 1.0 at the latest |
| Steam achievements and cloud saves | Agreed, by 1.0 |
| Achievements inside the game, the same list as on Steam (below) | Draft |
| Smooth play on a weak PC, with lower graphics settings if needed | Partly: High / Medium / Low built. Target: 30 FPS on Low on the owner's older PC (about 20 now), with a simpler picture; its specs are still needed (owner, 2026-12-30) |

### Achievements (first list, Draft)
- **Firsts:** first ride, first lease paid, first nap in the smog, first escape, first bribe, first swim in the sea.
- **Skill:** a perfect Crown ride, 10 rides without a scratch, a Streamer dare, a patrol car wrecked in the smog, a 5.0
  rating over 20 rides.
- **Funny:** a Partier sick in your cab, caught napping, punching the dashboard, two missed leases and still employed,
  a brand-new car wrecked on day one.
- **Long-term:** all passenger types carried, every zone in one day, $25k / $50k / $100k, retiring to the beach.

### Legal requirements
- No names, characters or scenes taken from films, and no real brands.
- Every third-party asset is logged in [LICENSES.md](LICENSES.md) before use. Allowed: CC0, CC-BY with credit, paid
  commercial licences, signed artist agreements. Not allowed: non-commercial or unknown sources.
- The Steam page must declare AI-generated content. That covers every voice and the ElevenLabs sound effects (marked in
  LICENSES.md, all made on a paid Pro plan). Steam's form also names narrative and localization, so texts written with AI are declared too (checked 2026-12-28).
- Any artist signs a short rights agreement before their work enters the build.
- Check made-up shop and company names against real trademarks before release.

## 12. Milestones

Order confirmed by the owner on 2026-12-17. Finish one before starting the next.

| # | Milestone | Done when |
|---|---|---|
| 1 | **Finish 0.7.2:** passenger acting. **Done:** the owner approved all 10 types (2026-12-28) | The owner has approved all 10 types |
| 2 | **Playtest** (in progress since 2026-12: the owner and friends play 0.7.2; open question: can $100,000 be reached in a reasonable time): owner's checklist, fixes, a 7-day career, weak PC and Linux checks, simulator update, then a build for friends | 3 outside players have each played about an hour and their feedback is logged |
| 3 | **Reasons to keep playing.** First part = version 0.8.0, started by the owner on 2026-12-30: FPS and weak PCs, both permits, auto-sonar, media app ([plan](docs/plan_0.8.0.md)). Then: upgrades, payment refusals, retire when you choose, balance | Day 10 plays differently from day 1, and a good driver reaches the goal in 25-35 days |
| 4 | **Name and store page:** trademark search (done, see below), then the taxi model, screenshots, trailer, Coming Soon page. **Started early, alongside 2 and 3** (owner, 2026-12-28): decisions, texts and checklist in [docs/steam_page.md](docs/steam_page.md) | The page is collecting wishlists |
| 5 | **Story and demo:** recurring characters, arc A, Hero ending, demo for a Steam Next Fest | The demo is submitted |
| 6 | **Early Access:** title theme, macOS build, sound pass, proofreading, licence review | The game is on sale |
| 7 | **Towards 1.0:** weather, arcs B and C with their endings, more radio, achievements, accessibility | All of section 2's 1.0 column is in |

**Name check so far:** the owner asked Gemini, which saw a medium risk from existing cargo companies and ticket
operators, and found no actual games. "Neon Dispatch" was added on its advice. The owner has since done the trademark
search: low risk on all the trade names (owner, 2026-12-28).

## 13. Open questions

| # | Question | Needed by milestone |
|---|---|---|
| 1 | Answered 2026-12-28: the owner's trademark search found low risk on all the trade names | - |
| 2 | Answered 2026-12-28: yes, Steam's AI form names narrative and localization | - |
| 3 | Who proofreads the Russian text? (The owner does Ukrainian.) | 6 |
| 4 | What are the specs of the owner's older PC? It becomes the weakest PC the game must run on, at 30 FPS on Low | 3 (0.8.0) |
| 5 | Upgrades: prices, levels, lost when the car is totalled? | 3 |
| 6 | Answered 2026-12-30: $5,000 after 20 rides, at the leasing depot, and it covers rides that only end in the Crown | - |
| 7 | Payment refusals: how often, why, the odds, what the weapon is | 3 |
| 8 | Retirement: where you choose it, and what still applies after the goal | 3 |
| 9 | Who makes the taxi model, and on what terms? | 4 |
| 10 | Is the yearly Apple developer fee worth it for launch, or does macOS come later? | 6 |
| 11 | Styles answered 2026-12-30: ambient electronic and jazz. Station names 2026-12-30: Diamond Station and Rich FM | 3 (0.8.0) |
| 12 | Owner's review of section 10: cast and the three arc plots | 5 |
| 13 | Quick Shift: unlocks between runs, or only a score? | After 1.0 |
| 14 | Answered 2026-12-30: free after 20 rides or $2,000 earlier, at the leasing depot; without it you fly in the smog blind and get no smog rides | - |

## 14. Decided on 2026-12-17

| Topic | Decision | Replaces |
|---|---|---|
| Requirements | TASK.md is the official version | Notion as the main source |
| First release | Early Access with arc A | "1.0 / Early Access", not chosen |
| Next step | Finish the acting, then playtest with friends before new features | |
| Career length | 6-9 hours | Confirms the earlier plan |
| Upgrades | Sold at the leasing depot | Idea of a PC at home |
| Permits | Crown only. **Changed on 2026-12-27:** Crown and Smog, the sonar comes with the Smog Permit | Smog Permit and Sky-Tier Permit |
| Payment refusals | Let go, argue or threaten | Confirms the earlier plan |
| After $100,000 | The player chooses when to retire | Career ends at once |
| Difficulty | One Career difficulty | Easy / Normal / Hard |
| Art | Original taxi, free packs for the rest | All final art from collaborators |
| Voices | Keep AI voices, declare them on Steam | Gibberish voices or actors |
| Launch systems | Windows, Linux, macOS | |
| Date and price | No date; under $10 | |
| Music | Title theme and 1-2 stations at launch. **Changed on 2026-12-30:** two stations with news, a scanner and MP3s, in 0.8.0 | Full radio |
| Weather | During Early Access | Never scheduled |
