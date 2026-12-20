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
| Move | W / A / S / D or arrows | Left stick / D-pad |
| Jog | Shift | Run shoulder / trigger |
| Sprint | Alt | Left stick over 78% |
| Variable jump | Space | A / Cross |
| Crouch | C | — |
| Slide | Shift or Alt + C | — |
| Roll | Q | — |
| Ledge climb | E | — |
| Light attack | J / left mouse | X / Square |
| Heavy attack | H / right mouse | — |
| Combo follow-up | V | — |
| Physical ragdoll | K | B / Circle |
| Get up | G | Y / Triangle |
| Camera | Captured mouse | Right stick |
| Zoom | Mouse wheel | — |
| Pause / resume | Esc | — |
| Performance HUD | F3 | — |
| Reset player | R | — |

The game captures the mouse after starting a session. Esc opens the pause menu and releases the cursor. Resume recaptures it. Gamepad support covers movement, camera, run, jump, ragdoll and recovery; the traversal / melee additions are currently keyboard and mouse actions.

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

### Mixamo fallback character

`assets/characters/mixamo_base.glb` is the compatibility fallback, not the primary runtime character. `scripts/advanced_player_controller.gd` first loads the UAL1 root-motion humanoid. When UAL1 is unavailable, it falls back to the base controller, which loads this Mixamo GLB and builds its own `AnimationTree`. The Mixamo fallback uses a 1D Idle / Walk / Run blendspace and one-shot Kick, Knockdown and GetUp states.

The supplied Mixamo model contains a 65-bone `mixamorig` skeleton and six native animation clips:

| Mixamo clip | Controller use |
| --- | --- |
| `idle` | Locomotion blendspace at 0 m/s |
| `walking` | Locomotion blendspace at walk speed |
| `running` | Locomotion blendspace at run speed |
| `kick` | Kick action (F / gamepad X) |
| `knock_down` | Knockdown pose (K / gamepad B) |
| `get_up` | Recovery action (G / gamepad Y) |

The verified Mixamo GLB is included directly in the Godot project at `assets/characters/mixamo_base.glb`. It is part of this game's End Use, not distributed as a separate model pack. Adobe permits Mixamo characters and animations in video games; its terms allow Content Files to be distributed only in connection with the End Use and not on a stand-alone basis. The optional local importer can rebuild the same file from either `metadata.zip` or `models.zip`:

```powershell
pwsh -ExecutionPolicy Bypass -File .\\tools\\import_mixamo_character.ps1 -ArchivePath "C:\\path\\to\\models.zip" -GodotExecutable "C:\\Godot\\Godot_v4.7.2-stable_win64.exe"
```

The importer accepts `public/assets/models/`, `dist/assets/models/` or the compact `models/` archive layout, reconstructs the three chunks, verifies the GLB 2.0 container, required clip names, byte size and SHA-256, then writes the local file under `assets/characters/`. The model is tracked as a project resource. When Godot is found, the optional importer also runs a headless asset import and the real Mixamo skeleton / AnimationTree smoke test automatically. The procedural fallback remains available if the model is temporarily removed. See [assets/characters/README.md](assets/characters/README.md) for details.

### Physical root-motion character

The player scene uses scripts/advanced_player_controller.gd when the UAL root-motion resources are present. UAL1 is the active 65-bone humanoid and UAL2 is merged into its AnimationPlayer as a second animation library. Both supplied libraries have the same 65 joint names, order and rest transforms, so the clips can be used on the same skeleton without a BoneMap retarget pass.

The controller processes AnimationTree on the fixed physics tick before the CharacterBody3D motor. It reads the authored root-motion delta, converts it to a requested world velocity, integrates gravity and jump forces, and then calls move_and_slide(). Walls, floor contact, slopes and step-up checks therefore resolve the actual world trajectory. Root motion never assigns the character transform directly and cannot move the collision body through a wall.

Measured locomotion calibration from the supplied root tracks:

| Clip | Root displacement | Duration | Derived speed |
| --- | ---: | ---: | ---: |
| Walk_Loop | 1.30 m | 1.333 s | 0.975 m/s |
| Jog_Fwd_Loop | 5.00 m | 0.933 s | 5.36 m/s |
| Sprint_Loop | 5.50 m | 0.667 s | 8.25 m/s |

The physical motor adds variable-height jumping, early-release gravity, stronger falling gravity, coyote time, jump buffering, air steering, external hit impulses, grounded friction, collision-aware step-up, ledge climb, roll, crouch movement, slide start/loop/exit, dash, hit reaction and melee actions. It also builds a 20-body PhysicalBoneSimulator3D ragdoll on the UAL1 Skeleton3D. Major torso, head, shoulder, arm, thigh, shin and foot bones receive collision shapes, realistic mass distribution and cone / hinge joints; finger and helper bones are intentionally excluded. Press K to enter physical knockdown, then G to recover into the UAL2 LayToIdle animation. High-force hits and wall impacts can also trigger the ragdoll. The CharacterBody collision capsule is disabled while the physical rig is active and restored during recovery; the camera tracks the simulated pelvis. It solves the launch speed against a target 1.35 m full-hold apex (the held-gravity phase is included in the calculation); early release is capped to a lower arc. Steep slopes above 30 degrees receive gravity projected onto the floor plane and reduced dynamic friction, producing downhill acceleration while mild slopes retain static grip. The slope motor is clamped to 12 m/s and the step-up probe is collision-tested before it changes the body transform.

| Action | Key |
| --- | --- |
| Walk / jog | WASD + Shift |
| Sprint | Alt |
| Jump | Space |
| Crouch / crouch walk | C |
| Slide | Hold Shift or Alt, then C |
| Roll | Q |
| Ledge climb | E while facing a climbable ledge |
| Light attack | J or left mouse |
| Heavy attack | H or right mouse |
| Combo follow-up | V |
| Physical ragdoll / recover | K / G |
| Reset | R |

The UAL root-motion assets are CC0 1.0 and are embedded as game project content. Import both from the supplied archive with:

```powershell
pwsh -ExecutionPolicy Bypass -File .\tools\import_universal_animation_library.ps1 -ArchivePath "C:\path\to\Universal Animation Library 212.zip"
```

The importer verifies both GLB 2.0 containers, pinned byte sizes and SHA-256 values, required animation names, the 65-bone hierarchy, matching joint order and matching rest transforms. See assets/animation_library/README.md.

If the UAL root-motion files are absent, the controller falls back to the existing Mixamo character and then to the procedural placeholder. No audio is introduced.
## QA / known limits

- The main menu, settings and pause UI are created in GDScript; no external UI plugin is required.
- The previous automatic-run condition has been corrected: keyboard movement no longer triggers sprint without Shift. Analog gamepad stick sprint remains threshold-based.
- Audio is absent by design.
- The current sandbox is a controller test level, not a finished RPG world.
- GitHub Actions runs Godot 4.7.2 headless resource import, character / animation smoke tests and advanced root-motion physics tests when the CC0 UAL assets are present.
- The root-motion motor is collision-resolved by CharacterBody3D; animation is the authored motion source, but it is never allowed to bypass collision physics.

## Project structure

```text
34215/
├── scenes/
│   ├── game.tscn
│   ├── player/player.tscn
│   └── ui/main_menu.tscn
├── scripts/
│   ├── active_ragdoll.gd
│   ├── advanced_player_controller.gd
│   ├── game_settings.gd
│   ├── player_controller.gd
│   └── ui/
│       ├── menu_ui.gd
│       ├── main_menu.gd
│       └── game_menu.gd
├── assets/characters/       # Mixamo and UAL1 root-motion character assets
├── assets/animation_library/ # UAL2 root-motion actions + CC0 license
├── tools/
│   ├── import_mixamo_character.ps1
│   └── import_universal_animation_library.ps1
├── tests/
│   ├── advanced_physics_smoke.gd
│   └── character_animation_smoke.gd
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
