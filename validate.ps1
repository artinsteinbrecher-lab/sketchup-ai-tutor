$ErrorActionPreference = "Stop"
$projectRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$sourceRoot = Join-Path $projectRoot "src"

$required = @(
    "sketchup_ai_tutor.rb",
    "sketchup_ai_tutor\main.rb",
    "sketchup_ai_tutor\settings_store.rb",
    "sketchup_ai_tutor\curriculum.rb",
    "sketchup_ai_tutor\knowledge_service.rb",
    "sketchup_ai_tutor\activity_tracker.rb",
    "sketchup_ai_tutor\context_service.rb",
    "sketchup_ai_tutor\capture_service.rb",
    "sketchup_ai_tutor\api_client.rb",
    "sketchup_ai_tutor\ui\index.html",
    "sketchup_ai_tutor\ui\styles.css",
    "sketchup_ai_tutor\ui\app.js",
    "sketchup_ai_tutor\scripts\capture_window.ps1"
)

foreach ($relative in $required) {
    $path = Join-Path $sourceRoot $relative
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Missing file: $relative"
    }
}

$node = Get-Command node -ErrorAction Stop
& $node.Source --check (Join-Path $sourceRoot "sketchup_ai_tutor\ui\app.js")
if ($LASTEXITCODE -ne 0) {
    throw "app.js syntax check failed."
}

$captureScript = Get-Content -LiteralPath (Join-Path $sourceRoot "sketchup_ai_tutor\scripts\capture_window.ps1") -Raw
$tokens = $null
$errors = $null
[System.Management.Automation.Language.Parser]::ParseInput($captureScript, [ref]$tokens, [ref]$errors) | Out-Null
if ($errors.Count -gt 0) {
    throw "Window capture script syntax check failed: $($errors[0].Message)"
}

$rubyFiles = Get-ChildItem -LiteralPath $sourceRoot -Recurse -File -Filter "*.rb"
foreach ($rubyFile in $rubyFiles) {
    $text = Get-Content -LiteralPath $rubyFile.FullName -Raw -Encoding UTF8
    if ($text -match "`0") {
        throw "Ruby file contains a NUL byte: $($rubyFile.FullName)"
    }
    if ($text -notmatch "frozen_string_literal") {
        throw "Ruby file is missing the frozen string header: $($rubyFile.FullName)"
    }
}

Write-Output "Required files: $($required.Count)"
Write-Output "JavaScript: PASS"
Write-Output "PowerShell: PASS"
Write-Output "Ruby basic checks: $($rubyFiles.Count) files"
