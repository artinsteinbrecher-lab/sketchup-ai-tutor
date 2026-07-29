param(
    [string]$Configuration = "Release"
)

$ErrorActionPreference = "Stop"
$projectRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$sourceRoot = Join-Path $projectRoot "src"
$distRoot = Join-Path $projectRoot "dist"
$stagingRoot = Join-Path $distRoot "rbz"
$zipPath = Join-Path $distRoot "SketchUp-AI-Tutor-0.2.0.zip"
$rbzPath = Join-Path $distRoot "SketchUp-AI-Tutor-0.2.0.rbz"

if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot "sketchup_ai_tutor.rb"))) {
    throw "Extension entry file not found."
}

if (Test-Path -LiteralPath $stagingRoot) {
    $resolvedStaging = [System.IO.Path]::GetFullPath($stagingRoot)
    if (-not $resolvedStaging.StartsWith($distRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to clean a path outside the project output directory."
    }
    Remove-Item -LiteralPath $resolvedStaging -Recurse -Force
}

New-Item -ItemType Directory -Path $stagingRoot -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $sourceRoot "sketchup_ai_tutor.rb") -Destination $stagingRoot
Copy-Item -LiteralPath (Join-Path $sourceRoot "sketchup_ai_tutor") -Destination $stagingRoot -Recurse

foreach ($artifact in @($zipPath, $rbzPath)) {
    if (Test-Path -LiteralPath $artifact) {
        Remove-Item -LiteralPath $artifact -Force
    }
}

Compress-Archive -Path (Join-Path $stagingRoot "*") -DestinationPath $zipPath -CompressionLevel Optimal
Move-Item -LiteralPath $zipPath -Destination $rbzPath
Remove-Item -LiteralPath $stagingRoot -Recurse -Force

$file = Get-Item -LiteralPath $rbzPath
Write-Output "RBZ=$($file.FullName)"
Write-Output "SIZE=$($file.Length)"
Write-Output "SHA256=$((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash)"
