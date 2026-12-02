# Skyfare (working title: Taxi 2049)

Flying-cab survival sim in a 600-floor smog megacity. Built with Godot 4.7 (GDScript).
Design docs, roadmap and decisions live in Notion under **Taxi 2049**.

## Run it

1. Open Godot 4.7, choose **Import**, pick this folder's `project.godot`.
2. Press **F5** (Run Project).

## How to play (M3)

Every morning at 06:00 the car lease ($600) is taken from your money. Miss it three days in a row
and you're fired. Take rides from the Hailr app, keep passengers happy (fly fast, don't crash) for
pay, tips and stars. Keep your rating above 3.5. Save $100,000 (minus any debt) to retire to the beach.

Look after yourself and the car:
- **Fuel** burns faster the higher you fly and when climbing. Hover still on a blue **FUEL** pump
  (or at your garage) to refuel. Empty tank: the car sinks; press T for a tow home ($300).
- **Fatigue** makes the controls lag and wobble, then you micro-sleep and black out. Sleep (Z) at
  home for free, in purple **SLEEP PODS** ($50), or nap anywhere (police may fine you).
- **Hunger** speeds up fatigue and rage. Eat (G) at orange food stalls (cheap in the smog, pricey up top).
- **Rage** (no tips, bad ratings, crashes) makes passengers impatient; hold V to breathe.
- The **Crown** charges an airspace toll per second. A **totalled** car sinks slowly in flames, adds $10,000
  to your debt (paid off $500 each morning with the lease), and the leasing company leaves a new car,
  with a new number plate, at their depot on floor 400 (north side of your home tower, in the Lanes).
- Damage shows: sparks on every scrape, soot and scratches where you hit, cracked partition glass and
  mirror from 50 %, blood from 75 %. Repairs (G at the garage) clean it all up.
- Passengers come out of a doorway with a sliding door (building stops), ride the taxi's electric stairs and sit down in the cab, in a short cut-in scene (Enter skips it). The taxi floats out of its garage at the start.
The game opens on a title menu over the live city: Continue, Careers (3 save slots: play, delete,
start a new one), New career, How to play, Controls, Settings (language), Quit. A new career takes
four steps: the driver's name, look (from the character models), one strength and one flaw, and the
Hailr contract. In the game, Esc (gamepad Start) pauses: Resume, How to play, Controls, Settings,
Save & exit to menu, Quit. A finished career (fired or retired) stays in its slot until you delete it.
The game autosaves every morning, after each ride, at the garage and when you leave.

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Throttle / brake | W / S (or arrows) | Right / left trigger |
| Turn 90° | A / D | Left stick |
| Strafe | Q / E | Right stick X |
| Climb / descend | Space / Ctrl | Right stick Y |
| Boost | Shift | A |
| Sonar ping | R | Y |
| Phone (ride offers) | Tab | D-pad up |
| Accept ride 1 / 2 / 3 | 1 / 2 / 3 | D-pad left / down / right |
| Use: repair at the garage, eat at a food stall | G | B |
| Sleep (home / pods) or nap | Z | Right shoulder |
| Breathe (calm down) | hold V | Left shoulder |
| Tow (when out of fuel) | T | Left stick click |
| Route home (no ride active; press again to cancel) | H | Right stick click |
| Mirror layout (inset / split / off) | M | X |
| Controls help | F1 | |
| Language (EN / UK / RU) | F2 | |
| Skip a cut-in scene | Enter | Start |
| Reset car | Backspace | Back |
| Pause menu | Esc | Start |
| Menus: move / choose / back | arrows / Enter / Esc (or mouse) | D-pad / A / B |

## Layout

- `scenes/main.tscn`: entry scene (everything is built in code for now)
- `scripts/main.gd`: wires everything together, builds the home tower and the two garages (home, floor 203; leasing depot, floor 400), garage repair
- `scripts/economy.gd`: all money and balance numbers in one place
- `scripts/game_state.gd`: money, clock, lease, rating, win/lose, save/load
- `scripts/career.gd`: career save slots and settings; `scripts/menu.gd`: title menu, new career, pause and end screens
- `scripts/fares.gd`: ride offers, pickup/drop-off, passenger patience, pay and rating
- `scripts/needs.gd`: fuel, fatigue, hunger, rage, traits, sleep/naps, eating, tow, totalled car, Crown toll
- `scripts/stations.gd` + `scripts/services.gd`: fuel pumps, food stalls, sleep pods (placement / visuals)
- `scripts/stop_names.gd`: translated stop names and street addresses
- `scripts/phone.gd`: Hailr app UI
- `scripts/navigator.gd`: route line to the current pickup/drop-off
- `scripts/world.gd`: world scale and layer heights (smog, Lanes, Crown)
- `scripts/city_streamer.gd`: endless skyscraper city generated around the player
- `scripts/city_gen.gd`: thread-safe generation of towers and obstacles
- `scripts/traffic.gd`: mixed traffic (6 vehicle types) between the smog and the Crown
- `scripts/sonar.gd` + `shaders/sonar_pass.gdshader`: red sonar ring that reveals surfaces through the smog
- `scripts/rear_view.gd`: rear-view mirror (flipped like a real mirror, a slice of the driver's face, cracks)
- `scripts/car_fx.gd`: damage look: sparks, soot/scratch decals, cracked glass, blood
- `scripts/cutscenes.gd`: cut-in scenes: electric stairs on/off board, the totalled car's fall, leaving a garage
- `scripts/plates.gd`: punny number plates
- `scripts/atmosphere.gd`: sky, sun, day/night and smog
- `scripts/car.gd`: arcade hover-car controller (90° grid turns), damage, passenger seat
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

Economy simulator: `godot --headless --path . --script res://tools/econ_sim.gd` prints net income
per day and days to the goal for several driving strategies, using the numbers in `economy.gd`.
