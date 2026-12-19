# 34215 — Third-Person RPG Prototype

A native Godot 4.7+ third-person movement sandbox built on the original low-poly Prototype Kit. The configured main scene is `res://scenes/game.tscn`; the original kit showcase remains available as `res://demo.tscn`.

## Run

Open the project in Godot 4.7 or newer and press **F5**.

## Controls

| Action | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Move | W / A / S / D or arrow keys | Left stick |
| Run | Shift | L1 / R1 or push the left stick past 78% |
| Jump | Space | A / Cross |
| Kick | F | X / Square |
| Fall down | K | B / Circle |
| Get up | G | Y / Triangle |
| Camera | Captured mouse | Right stick |
| Zoom | Mouse wheel | — |
| Release / capture mouse | Esc / left click | — |
| Reset player | R | — |

The game captures the mouse on start. Press Esc to release it; click the game window to capture it again.

## Character controller

`scripts/player_controller.gd` is a native `CharacterBody3D` controller. Movement runs in `_physics_process()` and ends in Godot's `move_and_slide()`, which handles grounded collision response, slopes and wall sliding.

### Reference defaults (from the attached Third Person Gameplay Playtest spec)

| Parameter | Default |
| --- | ---: |
| Walk speed | 3.0 m/s |
| Run speed | 5.0 m/s |
| Jump velocity | 4.5 m/s |
| Gravity | 9.8 m/s² |
| Visual turn smoothing | 10 |
| Idle threshold | 0.15 m/s |
| Run state threshold | 3.5 m/s |
| Mouse sensitivity | 0.0022 |
| Camera mount height | 1.377 m |
| Camera shoulder offset | X 0.358 / Y 0.482 m |
| Camera spring length | 1.236 m |
| Camera FOV | 70° / 78° sprint |

### Camera presets

The Inspector exposes four camera layouts from the reference specification:

| Preset | Mount height | Shoulder offset | Arm length |
| --- | ---: | ---: | ---: |
| Shoulder | 1.377 m | (0.358, 0.482) | 1.236 m |
| Close combat | 1.44 m | (0.46, 0.24) | 0.95 m |
| Wide chase | 1.5 m | (0, 0.65) | 2.35 m |
| Isometric | 1.75 m | (0, 2.1) | 3.3 m |

Set **Use Custom Camera Settings** to keep manually entered mount, offset and arm values instead of applying the selected preset.

### Included systems

- Camera-relative movement, acceleration, deceleration and air control.
- Grounded movement with slope limit, floor snapping and constant ground speed.
- Jump buffering and coyote time.
- Smooth facing direction, sprint detection and dynamic sprint FOV.
- SpringArm camera collision, shoulder offset, mouse/gamepad look and scroll zoom.
- Landing and wall-impact camera trauma shake.
- Locomotion state machine: idle, walk, run, jump, fall, landing, kick, knock down and get up.
- Keyboard, analog left stick, right-stick camera and common gamepad buttons.
- Procedurally animated low-poly humanoid fallback rig.

### Animation-ready model slot

The controller automatically searches beneath `Player` for an `AnimationPlayer`. When one is present, the procedural placeholder rig is hidden and available clips are used when their names match:

- `idle`
- `walking`
- `running`
- `kick`
- `knock_down`
- `get_up`

Optional `jump`, `fall` and `landing` clips are also used when present. This keeps the controller compatible with a Mixamo-style rig without hard-coupling movement to a specific skeleton path. The current repository still uses the procedural fallback; the model file from the reference archive has not been committed as a binary asset.

## Test environment

`scenes/game.tscn` reuses the existing prototype-kit floors, platform, ramp, stairs, checkpoint and coin. The original `demo.tscn` and generated kit assets are preserved.

## Project structure

```text
34215/
├── scenes/
│   ├── game.tscn
│   └── player/
│       └── player.tscn
├── scripts/
│   └── player_controller.gd
├── pieces/                 # generated prototype-kit scenes
├── prototype_kit.glb
├── prototype_kit_library.tres
├── demo.tscn               # original showcase
└── project.godot
```

---

## Original Prototype Kit

A low-poly greybox kit for Godot 4.8 and 4.7: floors, a platform, a ramp, stairs, a wall, a doorway, a coin and a checkpoint. Every piece is built on a 1 m grid with its origin on a grid point. Walkable pieces and walls get collision on import.

Full explanation: <https://godotlearning.com/assets/prototype-kit>

## Licence

The original Prototype Kit is CC0 1.0 Universal. See `LICENSE.txt`.
