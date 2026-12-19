# 34215 — Third-Person RPG Prototype

A native Godot 4.7+ third-person movement sandbox built on the original low-poly Prototype Kit. This build is intentionally **silent**: it contains no audio players, sound assets, audio manager or audio settings.

## Start

Open the project in Godot 4.7+ and press **F5**. The project now launches into the main menu.

## Main menu

- **Start Game** — loads the playable movement sandbox.
- **Settings** — selects camera preset, mouse sensitivity, vertical inversion, debug HUD and fullscreen mode.
- **Controls** — displays keyboard, mouse and gamepad mappings.
- **Quit** — exits the application.

Settings are stored locally in `user://34215_settings.cfg`.

## In-game

Press **Esc** to pause or resume. The pause menu provides Resume, Settings and Main Menu. Press **F3** to toggle the performance HUD.

### Controls

| Action | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Move | W / A / S / D or arrow keys | Left stick / D-pad |
| Walk | Default movement | Partial stick |
| Run | Shift | L1 / R1 / RT or left-stick tilt over 78% |
| Jump | Space | A / Cross |
| Kick | F | X / Square |
| Fall down | K | B / Circle |
| Get up | G | Y / Triangle |
| Camera | Captured mouse | Right stick |
| Zoom | Mouse wheel | — |
| Pause / resume | Esc | — |
| Performance HUD | F3 | — |
| Reset player | R | — |

The game captures the mouse after starting a session. Esc opens the pause menu and releases the cursor. Resume recaptures it.

## Character controller

`scripts/player_controller.gd` is a native `CharacterBody3D` controller. Movement runs in `_physics_process()` and ends in Godot's `move_and_slide()`, which handles collision response, floor following and wall sliding.

### Reference movement values

| Parameter | Default |
| --- | ---: |
| Walk speed | 3.0 m/s |
| Run speed | 5.0 m/s |
| Jump velocity | 4.5 m/s |
| Gravity | 9.8 m/s² |
| Ground acceleration | 18 |
| Ground deceleration | 22 |
| Air control | 0.45 |
| Slope limit | 48° |
| Floor snap | 0.35 m |
| Coyote time | 0.12 s |
| Jump buffer | 0.16 s |
| Visual turn smoothing | 10 |

### Camera presets

| Preset | Mount height | Offset X/Y | Arm length |
| --- | ---: | ---: | ---: |
| Shoulder | 1.377 m | 0.358 / 0.482 | 1.236 m |
| Close combat | 1.44 m | 0.46 / 0.24 | 0.95 m |
| Wide chase | 1.5 m | 0 / 0.65 | 2.35 m |
| Isometric | 1.75 m | 0 / 2.1 | 3.3 m |

Also included: SpringArm collision, mouse and gamepad look, zoom, dynamic sprint FOV, deterministic camera trauma shake, jump buffering, coyote time, locomotion state machine, impact detection and a procedural humanoid fallback rig.

### Animation-ready model slot

The controller searches below `Player` for an `AnimationPlayer`. If found, it uses clips named `idle`, `walking`, `running`, `kick`, `knock_down` and `get_up`; optional `jump`, `fall` and `landing` clips are supported. The current repository contains the procedural fallback mannequin. The supplied reference archive includes a 2.85 MB Mixamo GLB with six clips, but it is not included in this commit because the GitHub connector cannot upload that binary asset directly.

## QA / known limits

- The main menu, settings and pause UI are created in GDScript; no external UI plugin is required.
- The previous automatic-run condition has been corrected: keyboard movement no longer triggers sprint without Shift. Analog gamepad stick sprint remains threshold-based.
- Audio is absent by design.
- The current sandbox is a controller test level, not a finished RPG world.
- Static scene/script consistency checks have been performed. A Godot editor/runtime launch test still requires Godot 4.7+ on a local machine; there is no Godot executable in the editing environment.

## Project structure

```text
34215/
├── scenes/
│   ├── game.tscn
│   ├── player/player.tscn
│   └── ui/main_menu.tscn
├── scripts/
│   ├── game_settings.gd
│   ├── player_controller.gd
│   └── ui/
│       ├── menu_ui.gd
│       ├── main_menu.gd
│       └── game_menu.gd
├── pieces/
├── prototype_kit.glb
├── prototype_kit_library.tres
└── demo.tscn
```

## Original Prototype Kit

A low-poly greybox kit for Godot 4.8 and 4.7. All kit pieces share one material and one 64 × 64 palette. Full explanation: <https://godotlearning.com/assets/prototype-kit>

## Licence

The original Prototype Kit is CC0 1.0 Universal. See `LICENSE.txt`.
