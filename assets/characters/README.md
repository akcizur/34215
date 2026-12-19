# Mixamo character — project asset

The Mixamo character is included directly in this Godot project:

    assets/characters/mixamo_base.glb

Godot loads it at runtime as:

    res://assets/characters/mixamo_base.glb

The committed model is the exact GLB reconstructed from the user-supplied `models.zip`: 2,849,736 bytes, GLB 2.0, SHA-256 `f9e8063df4c058ce4ce5c68cb0fe3d264f5a61aeb72bf00a84f051806a9e9a08`.

## Included skeleton and animations

- 65-bone `mixamorig` skeleton
- `idle`
- `walking`
- `running`
- `kick`
- `knock_down`
- `get_up`

The player controller creates the AnimationTree at runtime. Locomotion uses a 1D Idle/Walk/Run blendspace. Kick, Knockdown and GetUp are one-shot states. Optional Jump/Fall/Landing clips are picked up automatically if added to a later compatible model.

## Asset use

The GLB is referenced by the player controller and is part of the 34215 game project. Do not copy, sell, publish or redistribute it as a separate model or animation pack.

Adobe's current terms allow Content Files to be modified and distributed only in connection with the End Use into which they are embedded; standalone distribution outside that End Use is prohibited. Mixamo's FAQ explicitly lists video games as an allowed project type.

- https://helpx.adobe.com/creative-cloud/faq/mixamo-faq.html
- https://www.adobe.com/legal/terms.html#3-6-content-files

The optional `tools/import_mixamo_character.ps1` script can reconstruct the identical binary from the original split ZIPs and verify the checksum. It is not required for normal project use.
