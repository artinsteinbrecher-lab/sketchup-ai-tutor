param(
    [string]$SketchUpVersion = "SketchUp 2024"
)

$ErrorActionPreference = "Stop"
$pluginsRoot = Join-Path $env:APPDATA "SketchUp\$SketchUpVersion\SketchUp\Plugins"
$targetFolder = Join-Path $pluginsRoot "sketchup_ai_tutor"
$targetLoader = Join-Path $pluginsRoot "sketchup_ai_tutor.rb"

if (Get-Process -Name SketchUp -ErrorAction SilentlyContinue) {
    throw "Close SketchUp before uninstalling the extension."
}

$resolvedPlugins = [System.IO.Path]::GetFullPath($pluginsRoot)
foreach ($target in @($targetFolder, $targetLoader)) {
    if (-not (Test-Path -LiteralPath $target)) {
        continue
    }
    $resolvedTarget = [System.IO.Path]::GetFullPath($target)
    if (-not $resolvedTarget.StartsWith($resolvedPlugins, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to delete a path outside the SketchUp Plugins directory."
    }
    Remove-Item -LiteralPath $resolvedTarget -Recurse -Force
}

Write-Output "SketchUp AI Tutor has been uninstalled."
Write-Output "Progress and non-secret settings remain in %APPDATA%\SketchUpAITutor."
