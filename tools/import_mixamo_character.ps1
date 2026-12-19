[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $ArchivePath,

    [string] $OutputPath,

    [string] $GodotExecutable = "godot"
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$expectedSize = 2849736
$expectedSha256 = "f9e8063df4c058ce4ce5c68cb0fe3d264f5a61aeb72bf00a84f051806a9e9a08"
$requiredAnimations = @("idle", "walking", "running", "kick", "knock_down", "get_up")
$partSuffixes = @(
    "mixamo_base.glb.part01",
    "mixamo_base.glb.part02",
    "mixamo_base.glb.part03"
)

if (-not (Test-Path -LiteralPath $ArchivePath -PathType Leaf)) {
    throw "Archive not found: $ArchivePath"
}

$archiveFullPath = (Resolve-Path -LiteralPath $ArchivePath).Path
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $repoRoot "assets/characters/mixamo_base.glb"
}
else {
    $parentDirectory = Split-Path -Parent $OutputPath
    if ([string]::IsNullOrWhiteSpace($parentDirectory)) {
        $parentDirectory = $repoRoot
    }
    $parentDirectory = [System.IO.Path]::GetFullPath($parentDirectory)
    $OutputPath = Join-Path $parentDirectory (Split-Path -Leaf $OutputPath)
}

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$archive = [System.IO.Compression.ZipFile]::OpenRead($archiveFullPath)
$parts = [System.Collections.Generic.List[byte[]]]::new()

try {
    foreach ($suffix in $partSuffixes) {
        # The supplied archive has matching public/ and dist/ copies.
        # Prefer the production public copy, then use dist as a fallback.
        $publicPath = "public/assets/models/$suffix"
        $distPath = "dist/assets/models/$suffix"
        $modelsPath = "models/$suffix"
        $entry = $archive.GetEntry($publicPath)

        if ($null -eq $entry) {
            $entry = $archive.GetEntry($distPath)
        }

        if ($null -eq $entry) {
            $entry = $archive.GetEntry($modelsPath)
        }

        if ($null -eq $entry) {
            $matchingEntries = @(
                $archive.Entries | Where-Object {
                    $_.FullName.EndsWith("/$suffix", [System.StringComparison]::OrdinalIgnoreCase) -or
                    $_.FullName.Equals($suffix, [System.StringComparison]::OrdinalIgnoreCase)
                }
            )

            if ($matchingEntries.Count -ne 1) {
                throw "Could not resolve a unique ZIP entry for $suffix; found $($matchingEntries.Count)."
            }

            $entry = $matchingEntries[0]
        }

        $entryStream = $entry.Open()
        $memoryStream = [System.IO.MemoryStream]::new()
        try {
            $entryStream.CopyTo($memoryStream)
            $parts.Add($memoryStream.ToArray())
        }
        finally {
            $entryStream.Dispose()
            $memoryStream.Dispose()
        }
    }
}
finally {
    $archive.Dispose()
}

New-Item -ItemType Directory -Force -Path (Split-Path -Parent $OutputPath) | Out-Null
$outputStream = [System.IO.File]::Open(
    $OutputPath,
    [System.IO.FileMode]::Create,
    [System.IO.FileAccess]::Write,
    [System.IO.FileShare]::None
)
try {
    foreach ($part in $parts) {
        $outputStream.Write($part, 0, $part.Length)
    }
}
finally {
    $outputStream.Dispose()
}

$bytes = [System.IO.File]::ReadAllBytes($OutputPath)
if ($bytes.Length -ne $expectedSize) {
    Remove-Item -LiteralPath $OutputPath -Force -ErrorAction SilentlyContinue
    throw "Unexpected Mixamo GLB size: $($bytes.Length). Expected $expectedSize bytes."
}

$magic = [System.Text.Encoding]::ASCII.GetString($bytes, 0, 4)
$declaredLength = [System.BitConverter]::ToUInt32($bytes, 8)
$jsonChunkLength = [System.BitConverter]::ToUInt32($bytes, 12)
$jsonChunkType = [System.Text.Encoding]::ASCII.GetString($bytes, 16, 4)

if ($magic -ne "glTF" -or $declaredLength -ne $bytes.Length -or $jsonChunkType -ne "JSON") {
    Remove-Item -LiteralPath $OutputPath -Force -ErrorAction SilentlyContinue
    throw "The reconstructed file is not a valid GLB 2.0 container."
}

$jsonText = [System.Text.Encoding]::UTF8.GetString($bytes, 20, [int]$jsonChunkLength).Trim([char]0, [char]32)
$glbJson = $jsonText | ConvertFrom-Json
$animationNames = @($glbJson.animations | ForEach-Object { [string]$_.name })
$missingAnimations = @($requiredAnimations | Where-Object { $_ -notin $animationNames })

if ($missingAnimations.Count -gt 0) {
    Remove-Item -LiteralPath $OutputPath -Force -ErrorAction SilentlyContinue
    throw "The GLB is missing required Mixamo clips: $($missingAnimations -join ', ')."
}

$actualSha256 = (Get-FileHash -LiteralPath $OutputPath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actualSha256 -ne $expectedSha256) {
    Remove-Item -LiteralPath $OutputPath -Force -ErrorAction SilentlyContinue
    throw "The archive produced an unexpected GLB SHA-256: $actualSha256."
}

Write-Host ""
Write-Host "Mixamo character reconstructed and verified." -ForegroundColor Green
Write-Host "Output:       $OutputPath"
Write-Host "Size:         $($bytes.Length.ToString('N0')) bytes"
Write-Host "SHA-256:      $actualSha256"
Write-Host "Animations:   $($animationNames -join ', ')"
Write-Host ""
Write-Host "The GLB is a game asset at res://assets/characters/mixamo_base.glb. Keep it embedded in the 34215 End Use; do not redistribute it as a standalone asset."
Write-Host ""

$godotCommand = Get-Command -Name $GodotExecutable -ErrorAction SilentlyContinue
if ($null -ne $godotCommand) {
    $godotPath = $godotCommand.Source
    Write-Host "Running Godot resource import..." -ForegroundColor Cyan
    & $godotPath --headless --editor --path $repoRoot --import --quit
    if ($LASTEXITCODE -ne 0) {
        throw "Godot resource import failed with exit code $LASTEXITCODE."
    }

    Write-Host "Running real Mixamo character / AnimationTree smoke test..." -ForegroundColor Cyan
    & $godotPath --headless --path $repoRoot --script "res://tests/character_animation_smoke.gd"
    if ($LASTEXITCODE -ne 0) {
        throw "Godot Mixamo animation smoke test failed with exit code $LASTEXITCODE."
    }
}
else {
    Write-Warning "Godot executable '$GodotExecutable' was not found. The GLB is verified, but the Godot runtime test has not been run."
    Write-Host "Open the project in Godot 4.7.2+ and run: godot --headless --path . --script res://tests/character_animation_smoke.gd"
}
