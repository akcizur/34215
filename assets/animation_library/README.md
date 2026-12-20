# Root-motion humanoid assets

This project supports the Quaternius Universal Animation Library Standard root-motion exports:

- assets/characters/ual1_standard_rm.glb — primary 65-bone humanoid and locomotion set.
- assets/animation_library/ual2_standard_rm.glb — matching 65-bone action library.
- assets/animation_library/CC0-1.0.txt — original CC0 1.0 license text.

UAL1 and UAL2 are merged at runtime into one AnimationPlayer library. The import workflow verifies exact SHA-256 values, GLB 2.0 chunks, required clip names, joint order and rest transforms before importing them into Godot.

## Controller

scenes/player/player.tscn uses scripts/advanced_player_controller.gd.

- AnimationTree runs before the player motor on the fixed physics tick.
- AnimationTree.get_root_motion_position() supplies the authored displacement.
- Root displacement is converted to a requested velocity.
- Gravity, jump impulse, air steering and external hit impulses are integrated by the motor.
- CharacterBody3D.move_and_slide() resolves the requested trajectory against walls, floors and slopes.
- Root motion never teleports the CharacterBody through geometry.
- The GLB is part of the game project, not a stand-alone animation pack.

## Import from the supplied archive

```powershell
pwsh -ExecutionPolicy Bypass -File .\tools\import_universal_animation_library.ps1 -ArchivePath "C:\path\to\Universal Animation Library 212.zip"
```

The importer verifies both files and matching skeleton rests, then runs the real Godot smoke test when Godot 4.7.2+ is available.

## CC0

The Quaternius Standard packs are supplied as CC0 1.0 Universal. Keep the included license file with the project assets.