# Local Mixamo character asset

The controller looks for:

    res://assets/characters/mixamo_base.glb

This binary is deliberately **not tracked by Git**. The project repository contains the importer and runtime integration, not the standalone Mixamo source file.

## Import from the original metadata.zip

Run PowerShell 7 from the repository root:

    pwsh -ExecutionPolicy Bypass -File .\tools\import_mixamo_character.ps1 -ArchivePath "C:\path\to\metadata.zip"

The script reconstructs the three split GLB parts, validates the GLB 2.0 header, required animation names, exact byte size and SHA-256. It writes the result to this folder.

The imported model contains the mixamorig skeleton and six native clips:

- idle
- walking
- running
- kick
- knock_down
- get_up

## Licensing and repository policy

Mixamo characters and animations may be used in video games under Adobe's Mixamo FAQ. Adobe's Content Files terms nevertheless restrict distributing the raw Content Files on a standalone basis; distribution is tied to the End Use into which they are embedded. For that reason this raw GLB remains local and is excluded from Git.

- https://helpx.adobe.com/creative-cloud/faq/mixamo-faq.html
- https://www.adobe.com/legal/terms.html (section 3.6)

The game can still run without the local GLB: the procedural fallback mannequin remains enabled.

## The separately supplied UAL2 archive

Universal Animation Library 2 [Standard].zip is a separate Quaternius/UAL2 rig with 43 clips and a CC0 1.0 license. Its bone names/rest pose are not the same as the Mixamo skeleton. The current Mixamo controller does not directly apply those clips to the Mixamo model; doing so requires a proper humanoid retarget setup and rest-pose verification. The six native Mixamo clips above are the active character set.
