[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ArchivePath,

    [string]$GodotExecutable = ""
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression.FileSystem

$archivePath = (Resolve-Path -LiteralPath $ArchivePath).Path
$projectRoot = Split-Path -Parent $PSScriptRoot
$targets = @(
    @{
        Entry = "Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard_RM.glb"
        Destination = Join-Path $projectRoot "assets/characters/ual1_standard_rm.glb"
        Size = 7620504
        Sha256 = "be684571ed655a1b892c2c07e6e2aeca053b606c442d34004adaf1d944090d01"
    },
    @{
        Entry = "Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard_RM.glb"
        Destination = Join-Path $projectRoot "assets/animation_library/ual2_standard_rm.glb"
        Size = 8095936
        Sha256 = "814eee878f82934992d3ea746c539df25e981487109c591f5efbb8dd03286f99"
    }
)

function Read-GlbJson([byte[]]$Bytes, [string]$Label) {
    if ($Bytes.Length -lt 20) { throw "$Label is too short to be a GLB." }
    $magic = [System.Text.Encoding]::ASCII.GetString($Bytes, 0, 4)
    $version = [BitConverter]::ToUInt32($Bytes, 4)
    $declaredLength = [BitConverter]::ToUInt32($Bytes, 8)
    if ($magic -ne "glTF" -or $version -ne 2 -or $declaredLength -ne $Bytes.Length) {
        throw "$Label is not a valid GLB 2.0 container."
    }
    $jsonLength = [BitConverter]::ToUInt32($Bytes, 12)
    $jsonType = [System.Text.Encoding]::ASCII.GetString($Bytes, 16, 4)
    if ($jsonType -ne "JSON" -or 20 + $jsonLength -gt $Bytes.Length) {
        throw "$Label has an invalid JSON chunk."
    }
    $jsonText = [System.Text.Encoding]::UTF8.GetString($Bytes, 20, [int]$jsonLength).Trim([char]0, [char]32)
    return ($jsonText | ConvertFrom-Json)
}

$zip = [System.IO.Compression.ZipFile]::OpenRead($archivePath)
try {
    $decoded = @()
    foreach ($target in $targets) {
        $entry = $zip.GetEntry($target.Entry)
        if ($null -eq $entry) {
            # Accept archives that contain an enclosing version directory.
            $entry = $zip.Entries | Where-Object { $_.FullName.EndsWith($target.Entry, [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        }
        if ($null -eq $entry) { throw "Required GLB was not found in archive: $($target.Entry)" }

        $memory = [System.IO.MemoryStream]::new()
        $stream = $entry.Open()
        try { $stream.CopyTo($memory) } finally { $stream.Dispose() }
        $bytes = $memory.ToArray()
        $memory.Dispose()

        if ($bytes.Length -ne $target.Size) {
            throw "$($target.Entry) size mismatch. Expected $($target.Size), got $($bytes.Length)."
        }
        $sha = [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
        if ($sha -ne $target.Sha256) {
            throw "$($target.Entry) SHA-256 mismatch. Expected $($target.Sha256), got $sha."
        }

        $json = Read-GlbJson $bytes $target.Entry
        if ($json.skins.Count -lt 1 -or $json.skins[0].joints.Count -ne 65) {
            throw "$($target.Entry) does not contain the expected 65-bone humanoid rig."
        }
        $decoded += [pscustomobject]@{ Target = $target; Bytes = $bytes; Json = $json }
    }

    $names1 = @($decoded[0].Json.skins[0].joints | ForEach-Object { $decoded[0].Json.nodes[[int]$_].name })
    $names2 = @($decoded[1].Json.skins[0].joints | ForEach-Object { $decoded[1].Json.nodes[[int]$_].name })
    if (($names1 -join "|") -ne ($names2 -join "|")) {
        throw "UAL1 and UAL2 joint order differs; their animation tracks cannot be merged safely."
    }

    foreach ($item in $decoded) {
        $directory = Split-Path -Parent $item.Target.Destination
        New-Item -ItemType Directory -Force -Path $directory | Out-Null
        [System.IO.File]::WriteAllBytes($item.Target.Destination, $item.Bytes)
        Write-Host ("Imported {0} ({1:N0} bytes, SHA-256 {2})" -f $item.Target.Entry, $item.Bytes.Length, $item.Target.Sha256)
    }

    $licenseEntry = $zip.Entries | Where-Object { $_.FullName -match "Universal Animation Library 2?\[Standard\]/License\.txt$" } | Select-Object -First 1
    if ($null -ne $licenseEntry) {
        $licenseDestination = Join-Path $projectRoot "assets/animation_library/CC0-1.0.txt"
        $licenseStream = $licenseEntry.Open()
        $licenseReader = [System.IO.StreamReader]::new($licenseStream)
        try { $licenseText = $licenseReader.ReadToEnd() } finally { $licenseReader.Dispose(); $licenseStream.Dispose() }
        [System.IO.File]::WriteAllText($licenseDestination, $licenseText, [System.Text.UTF8Encoding]::new($false))
    }
}
finally {
    $zip.Dispose()
}

Write-Host "Both UAL libraries have matching 65-bone skeletons and verified root-motion GLBs."

if ([string]::IsNullOrWhiteSpace($GodotExecutable)) {
    $candidate = Get-Command godot -ErrorAction SilentlyContinue
    if ($null -eq $candidate) { $candidate = Get-Command godot4 -ErrorAction SilentlyContinue }
    if ($null -ne $candidate) { $GodotExecutable = $candidate.Source }
}

if (-not [string]::IsNullOrWhiteSpace($GodotExecutable)) {
    & $GodotExecutable --headless --editor --path $projectRoot --import --quit
    if ($LASTEXITCODE -ne 0) { throw "Godot import failed with exit code $LASTEXITCODE." }
    & $GodotExecutable --headless --path $projectRoot --script res://tests/advanced_physics_smoke.gd
    if ($LASTEXITCODE -ne 0) { throw "Advanced physics smoke test failed with exit code $LASTEXITCODE." }
} else {
    Write-Warning "Godot was not found. Open the project in Godot 4.7.2+ to import the GLBs and run the smoke test."
}
