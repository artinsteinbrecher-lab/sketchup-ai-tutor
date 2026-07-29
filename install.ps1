param(
    [string]$SketchUpVersion = "SketchUp 2024"
)

$ErrorActionPreference = "Stop"
$projectRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$sourceRoot = Join-Path $projectRoot "src"
$pluginsRoot = Join-Path $env:APPDATA "SketchUp\$SketchUpVersion\SketchUp\Plugins"
$targetFolder = Join-Path $pluginsRoot "sketchup_ai_tutor"
$targetLoader = Join-Path $pluginsRoot "sketchup_ai_tutor.rb"

if (Get-Process -Name SketchUp -ErrorAction SilentlyContinue) {
    throw "Close SketchUp before installing the extension."
}

if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot "sketchup_ai_tutor.rb"))) {
    throw "Extension source file not found."
}

New-Item -ItemType Directory -Path $pluginsRoot -Force | Out-Null

if (Test-Path -LiteralPath $targetFolder) {
    $resolvedTarget = [System.IO.Path]::GetFullPath($targetFolder)
    $resolvedPlugins = [System.IO.Path]::GetFullPath($pluginsRoot)
    if (-not $resolvedTarget.StartsWith($resolvedPlugins, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to overwrite a path outside the SketchUp Plugins directory."
    }
    Remove-Item -LiteralPath $resolvedTarget -Recurse -Force
}

if (Test-Path -LiteralPath $targetLoader) {
    Remove-Item -LiteralPath $targetLoader -Force
}

Copy-Item -LiteralPath (Join-Path $sourceRoot "sketchup_ai_tutor.rb") -Destination $targetLoader
Copy-Item -LiteralPath (Join-Path $sourceRoot "sketchup_ai_tutor") -Destination $targetFolder -Recurse

Write-Output "Installed to: $pluginsRoot"
Write-Output "Start SketchUp and choose Extensions > SketchUp AI Tutor."
Write-Output "If blocked, choose Approve Unidentified Extensions instead of Unrestricted."
