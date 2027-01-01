# Skyfare: Neon Dispatch

Flying-cab survival sim in a 600-floor smog megacity. Built with Godot 4.7 (GDScript).
Design docs, roadmap and decisions live in Notion.

## Run it

1. Open Godot 4.7, choose **Import**, pick this folder's `project.godot`.
2. Press **F5** (Run Project).

## How to play (M3)

Every morning at 06:00 the car lease ($600) is taken from your money. Miss it three days in a row
and you're fired. Take rides from the Farewell app, keep passengers happy (fly fast, don't crash) for
pay, tips and stars. Keep your rating above 3.5. Save $100,000 (minus any debt) to retire to the beach.

Look after yourself and the car:
- **Fuel** burns faster the higher you fly and when climbing. Hover still on a blue **FUEL** pump
  (the garage fills the car up while you're home) to refuel. Empty tank: the car sinks; press T for a tow home ($300).
- **Fatigue** makes the controls lag and wobble, then you micro-sleep and black out. Sleep in your
  bed at home for free, in purple **SLEEP PODS** ($50), or nap anywhere (above the smog a patrol may wake you with a stop).
- **Hunger** speeds up fatigue and rage. Eat (G) at orange food stalls (cheap in the smog, pricey up top).
- **Rage** (no tips, bad ratings, crashes) makes passengers impatient; hold V to breathe.
- A new taxi has no sonar and gets no smog or Crown rides. The leasing depot on floor 400 (G at its counter) fits the **Smog
  Permit** (sonar + smog rides; free after 20 rides, or $2,000), the **Crown Permit** ($5,000 after 20 rides) and the auto-sonar ($2,000).
- The **Crown** charges an airspace toll per second, until you have its permit. A **totalled** car sinks slowly in flames, adds $10,000
  to your debt (paid off $500 each morning with the lease), and the leasing company leaves a new car,
  with a new number plate, at their depot on floor 400 (north side of your home tower, in the Lanes).
- **Police** (Sky Patrol) patrol the Lanes and the Crown, not the smog. A patrol that sees you speeding
  (boosting past it), flying a car 50 %+ damaged or ramming it lights up: slow down and stop next to it,
  then pay (1), try a bribe (2) or drive off (3). Driving off starts a chase: out of their sight long
  enough and you lose them (the fine waits for your next stop). Chasers dive into the top of the smog
  after you (slower, and they can hit a building and go down) and follow you out over the suburbs, so
  go deep. A cruiser on your tail for a few seconds busts you (fines + $500 impound + 10 hours in a cell, car at the depot). A long
  chase becomes a manhunt: busted then = jail, career over. Crown cameras catch speeding over 140 km/h.
- Damage shows: sparks on every scrape, soot and scratches where you hit, cracked partition glass and
  mirror from 50 %, blood from 75 %. A repair at home (at the door: repair first) cleans it all up.
- **Home**: a tiny room behind your garage on floor 203, with a panoramic window onto the flowing
  smog and a lamp that never goes off. The game starts there. Fly up to the garage without a
  passenger and the taxi backs in by itself, then you're in the room. The clock stands still at home.
  A/D picks a thing, G uses it, each with a short cut-in: the bench bed (sleep 8 h), the teapot
  (tea: a little less tired and angry), the fridge (a $4 snack: a little less hungry), the TV (calms
  the rage), the door (down to the car; if it's damaged, "repair and go down" is picked by default, W/S switches to going as it is). Keys 1-4 are
  shortcuts for bed, tea, fridge, TV. The taxi leaves the garage in a smooth S-curve.
- Passengers come out of a doorway with a sliding door (building stops), ride the taxi's electric stairs and sit down in the cab, in a short cut-in scene (Enter skips it).
The game opens on a title menu over the live city: Continue, Careers (3 save slots: play, delete,
start a new one), How to play (with the Tutorial on top), Controls, Settings (language, sound volumes), Quit. A new career takes
four steps: game mode (Career or Creative), the driver (name and look on one screen: character model,
skin tone, hair colour incl. dyed pink/blue/green..., clothes colours; "Random character" rolls all of
it with a name that fits), one
strength and one flaw, and the Farewell contract (Career) or the rules (Creative: presets, starting money
and 12 switches: fuel, hunger, fatigue, rage, lease, Crown toll, getting fired, retirement goal,
police, traffic, damage, passenger patience). In the game, Esc (gamepad Start) pauses: Resume,
Creative rules (creative careers), How to play, Controls, Settings, Save & exit to menu, Quit.
The Tutorial (saved in its own slot `slot9.json`, resumed from the start of the lesson you left, restartable) teaches flying in a closed training area with rings, the smog and sonar,
damage and repairs at home, a first ride, fuel/food/sleep/rage, and a police stop; Esc can skip a step. A finished career (fired or retired) stays in its slot until you delete it.
The game autosaves every morning, after each ride, at home and when you leave, including where the
car is: quit out in the city and you carry on from that spot.

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Throttle / brake | W / S (or arrows) | Right / left trigger |
| Turn 45° (tap twice for a 90° turn into the cross street) | A / D | Left stick |
| Strafe | Q / E | Right stick X |
| Climb / descend | Space / Ctrl | Right stick Y |
| Boost | Shift | A |
| Sonar ping (needs the Smog Permit); held: auto-sonar off / on | R | Y |
| Phone: open / close | Tab / X | D-pad up |
| Phone: previous / next app (ride offers, Navi, Messages, bank, Radio) | Shift+Tab / Tab | D-pad up held + left / right |
| Accept ride 1 / 2 / 3 | 1 / 2 / 3 | D-pad left / down / right |
| Bank app: pay $1,000 of the debt / pay it all | 1 / 2 | D-pad left / down |
| Navi app: route to the nearest fuel / food / sleep pods (again: next nearest) | 1 / 2 / 3 | D-pad left / down / right |
| Navi app: route to the leasing depot | 4 | L3 |
| Cancel your route (Navi or home), phone open or not | 0 | |
| Full screen on / off | Alt+Enter | |
| Screenshot (saved in Pictures/Skyfare) | F11 | |
| Use: eat at a food stall; at home use the picked thing | G | B |
| At home: pick a thing / bed, tea, fridge, TV | A / D, 1-4 | Left stick, D-pad |
| Sleep (home / pods) or nap | Z | Right shoulder |
| Breathe (calm down) | hold V | Left shoulder |
| Tow (when out of fuel) | T | Left stick click |
| Route home (no ride active; press again to cancel) | H | Right stick click |
| Mirror layout (inset / split / off) | M | tap X |
| Look at the taxi from the front | hold F | hold X |
| Skip a cut-in scene | Enter | Start |
| Reset car | Backspace | Back |
| Pause menu | Esc | Start |
| Menus: move / choose / back | arrows / Enter / Esc (or mouse) | D-pad / A / B |

## Layout

- `scenes/main.tscn`: entry scene (everything is built in code for now)
- `scripts/main.gd`: wires everything together, builds the home tower and the two garages (home, floor 203; leasing depot, floor 400), garage repair
- `scripts/economy.gd`: all money and balance numbers in one place
- `scripts/game_state.gd`: money, clock, lease, rating, win/lose, save/load
- `scripts/sfx.gd`, `car_audio.gd`, `ambience.gd`: sound (buses, the taxi, layer ambience); sounds in `assets/audio/`
- `scripts/career.gd`: career save slots and settings; `scripts/menu.gd`: title menu, new career, pause and end screens
- `scripts/fares.gd`: ride offers, pickup/drop-off, passenger patience, pay and rating
- `scripts/needs.gd`: fuel, fatigue, hunger, rage, traits, sleep/naps, eating, tow, totalled car, Crown toll
- `scripts/stations.gd` + `scripts/services.gd`: fuel pumps, food stalls, sleep pods (placement / visuals)
- `scripts/stop_names.gd`: translated stop names and street addresses
- `scripts/phone.gd`: Farewell app UI
- `scripts/navigator.gd`: route line to the current pickup/drop-off
- `scripts/world.gd`: world scale and layer heights (smog, Lanes, Crown)
- `scripts/city_streamer.gd`: endless skyscraper city generated around the player
- `scripts/city_gen.gd`: thread-safe generation of towers and obstacles
- `scripts/police.gd`: Sky Patrol cruisers, heat 0-3, stops (pay / bribe / drive off), chases, busts, jail
- `scripts/traffic.gd`: mixed traffic (6 vehicle types) between the smog and the Crown; drivers brake, hop over / under and give way to each other, careless ones crash and fall burning
- `scripts/sonar.gd` + `shaders/sonar_pass.gdshader`: red sonar ring that reveals surfaces through the smog
- `scripts/rear_view.gd`: rear-view mirror (flipped like a real mirror, a slice of the driver's face, cracks)
- `scripts/car_fx.gd`: damage look: sparks, soot/scratch decals, cracked glass, blood
- `scripts/home.gd`: the driver's room (bed, teapot, fridge, TV, door), its cut-ins, flying home; `shaders/home_smog.gdshader` (the view out of the window), `shaders/home_tv.gdshader`
- `scripts/cutscenes.gd`: cut-in scenes: electric stairs on/off board, the totalled car's fall, leaving a garage, backing into the home garage
- `scripts/plates.gd`: punny number plates
- `scripts/atmosphere.gd`: sky, sun, day/night and smog
- `scripts/car.gd`: arcade hover-car controller (45° grid turns), damage, passenger seat
- `scripts/chase_camera.gd`: third-person chase camera
- `scripts/hud.gd`: HUD, ride info, messages, help, end screen
- `scripts/input_setup.gd`: all key/gamepad bindings
- `i18n/strings.csv`: all player-facing text in English, Ukrainian and Russian
- `LICENSES.md`: licence log for every third-party asset

## Test helpers

Pass after `--`, e.g. `godot --path . -- --new-game --test-fare`. Any of these skips the menu and plays
in a hidden test slot (`saves/slot0.json`), so the player's careers are never touched:

- `--autopilot`: flies the car automatically (for screenshots)
- `--spawn-y=1300`: start at a given height instead of the garage
- `--perf`: print frame times every 2 seconds
- `--new-game`: ignore the save file
- `--test-fare`: accept rides and teleport through pickup/drop-off automatically
- `--fast-clock=200`: run the game clock 200× faster
- `--lang=uk`: start in Ukrainian (`en`, `uk`, `ru`)
- `--auto-traits`: start a game with the default traits (skips the menu)
- `--test-needs`: refuel, eat, sleep, nap, run out of fuel, tow and total the car automatically
- `--test-police`: a damage stop (pay), a speeding stop (bribe), drive off and get busted mid-chase,
  hide in the smog (warrant + cut-in), a manhunt bust (jail ending); add `--police-scene=smog|lanes|nap`
  to jump straight to one "they lost you" cut-in or a patrol finding you napping
- `--tutorial`: play the tutorial (its own save); `--test-tutorial`: walk through every tutorial step by itself in slot 0 (`--test-tutorial-resume`: go on from that save)
  (rings flown by teleport, the police stop for real) and print `[test]` lines
- `--test-home`: with `--new-game`, uses everything in the room, leaves, parks in the street and
  saves; then without `--new-game`, loads that spot and flies back home

Economy simulator: `godot --headless --path . --script res://tools/econ_sim.gd` prints net income
per day and days to the goal for several driving strategies, using the numbers in `economy.gd`.
