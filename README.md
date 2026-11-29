# Skyfare (working title: Taxi 2049)

Flying-cab survival sim in a 600-floor smog megacity. Built with Godot 4.7 (GDScript).
Design docs, roadmap and decisions live in Notion under **Taxi 2049**.

## Run it

1. Open Godot 4.7, choose **Import**, pick this folder's `project.godot`.
2. Press **F5** (Run Project).

## Controls (M0)

| Action | Keyboard | Gamepad |
|---|---|---|
| Throttle / brake | W / S (or arrows) | Right / left trigger |
| Turn 90° | A / D | Left stick |
| Strafe | Q / E | Right stick X |
| Climb / descend | Space / Ctrl | Right stick Y |
| Boost | Shift | A |
| Sonar ping | R | Y |
| Mirror layout (inset / split / off) | M | X |
| Reset car | Backspace | Back |
| Quit | Esc | |

## Layout

- `scenes/main.tscn`: entry scene (everything is built in code for now)
- `scripts/main.gd`: wires everything together, builds the home tower and garage pad (floor 203)
- `scripts/world.gd`: world scale and layer heights (smog, Lanes, Crown)
- `scripts/city_streamer.gd`: endless skyscraper city generated around the player
- `scripts/traffic.gd`: mixed traffic (6 vehicle types) between the smog and the Crown
- `scripts/sonar.gd` + `shaders/sonar_pass.gdshader`: red sonar ring that reveals surfaces through the smog
- `scripts/city_gen.gd`: thread-safe generation of towers and obstacles
- `scripts/rear_view.gd`: rear-view mirror camera and layouts
- `scripts/atmosphere.gd`: sky, sun and smog (thick distance fog inside, fog floor seen from above)
- `scripts/car.gd`: arcade hover-car controller (90° grid turns) and damage
- `scripts/chase_camera.gd`: third-person chase camera
- `scripts/hud.gd`: debug HUD
- `scripts/input_setup.gd`: all key/gamepad bindings
- `LICENSES.md`: licence log for every third-party asset

Test helpers: `godot --path . -- --autopilot` flies the car automatically (for screenshots);
add `--spawn-y=1300` to start at a given height (e.g. in the traffic lanes) instead of the garage;
add `--perf` to print frame times every 2 seconds.
