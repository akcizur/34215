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

### Mixamo character and animation implementation

The player controller now loads a real Mixamo GLB from `res://assets/characters/mixamo_base.glb` and builds an `AnimationTree` at runtime. The tree uses a 1D locomotion blendspace for Idle / Walk / Run and one-shot states for Kick, Knockdown and GetUp. Cross-fades use the configurable animation blend time.

The supplied Mixamo model contains a 65-bone `mixamorig` skeleton and six native animation clips:

| Mixamo clip | Controller use |
| --- | --- |
| `idle` | Locomotion blendspace at 0 m/s |
| `walking` | Locomotion blendspace at walk speed |
| `running` | Locomotion blendspace at run speed |
| `kick` | Kick action (F / gamepad X) |
| `knock_down` | Knockdown pose (K / gamepad B) |
| `get_up` | Recovery action (G / gamepad Y) |

The verified Mixamo GLB is included directly in the Godot project at `assets/characters/mixamo_base.glb` and loaded from `res://assets/characters/mixamo_base.glb`. It is part of this game's End Use, not distributed as a separate model pack. Adobe permits Mixamo characters and animations in video games; its terms allow Content Files to be distributed only in connection with the End Use and not on a stand-alone basis. The optional local importer can rebuild the same file from either `metadata.zip` or `models.zip`:

```powershell
pwsh -ExecutionPolicy Bypass -File .\\tools\\import_mixamo_character.ps1 -ArchivePath "C:\\path\\to\\models.zip" -GodotExecutable "C:\\Godot\\Godot_v4.7.2-stable_win64.exe"
```

The importer accepts `public/assets/models/`, `dist/assets/models/` or the compact `models/` archive layout, reconstructs the three chunks, verifies the GLB 2.0 container, required clip names, byte size and SHA-256, then writes the local file under `assets/characters/`. The model is tracked as a project resource. When Godot is found, the optional importer also runs a headless asset import and the real Mixamo skeleton / AnimationTree smoke test automatically. The procedural fallback remains available if the model is temporarily removed. See [assets/characters/README.md](assets/characters/README.md) for details.

The separately uploaded `Universal Animation Library 2 [Standard].zip` contains 43 Quaternius clips on a different 65-bone rig and is CC0 1.0. It is not directly interchangeable with the Mixamo skeleton: BoneMap / SkeletonProfileHumanoid retargeting and rest-pose verification are required before using those clips on this character. The six native Mixamo clips are the active set in this build. Jump / Fall / Landing currently use the idle end of the locomotion blendspace because the supplied Mixamo GLB has no dedicated jump clips.

## QA / known limits

- The main menu, settings and pause UI are created in GDScript; no external UI plugin is required.
- The previous automatic-run condition has been corrected: keyboard movement no longer triggers sprint without Shift. Analog gamepad stick sprint remains threshold-based.
- Audio is absent by design.
- The current sandbox is a controller test level, not a finished RPG world.
- GitHub Actions runs Godot 4.7.2 headless import and a player smoke test. The CI path tests the audio-free procedural fallback and builds a synthetic AnimationTree to verify blendspace / one-shot transitions. Actual Mixamo animation playback still requires running the local importer first.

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
├── assets/characters/       # local-only Mixamo GLB; ignored by Git
├── tools/import_mixamo_character.ps1
├── tests/character_animation_smoke.gd
├── .github/workflows/godot-smoke.yml
├── pieces/
├── prototype_kit.glb
├── prototype_kit_library.tres
└── demo.tscn
```

## Original Prototype Kit

A low-poly greybox kit for Godot 4.8 and 4.7. All kit pieces share one material and one 64 × 64 palette. Full explanation: <https://godotlearning.com/assets/prototype-kit>

## Licence

The original Prototype Kit is CC0 1.0 Universal. See `LICENSE.txt`.
