param(
    [Parameter(Mandatory = $true)]
    [int]$ProcessId,

    [Parameter(Mandatory = $true)]
    [string]$OutputPath,

    [int]$MaxWidth = 1600
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

Add-Type @"
using System;
using System.Runtime.InteropServices;

public static class SketchUpTutorWindowApi
{
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
}
"@

$process = Get-Process -Id $ProcessId
$handle = $process.MainWindowHandle
if ($handle -eq [IntPtr]::Zero) {
    throw "SketchUp main window was not found."
}

$rect = New-Object SketchUpTutorWindowApi+RECT
if (-not [SketchUpTutorWindowApi]::GetWindowRect($handle, [ref]$rect)) {
    throw "Unable to read the SketchUp window bounds."
}

$width = [Math]::Max(1, $rect.Right - $rect.Left)
$height = [Math]::Max(1, $rect.Bottom - $rect.Top)
$source = New-Object System.Drawing.Bitmap($width, $height)
$graphics = [System.Drawing.Graphics]::FromImage($source)

try {
    $graphics.CopyFromScreen(
        $rect.Left,
        $rect.Top,
        0,
        0,
        $source.Size,
        [System.Drawing.CopyPixelOperation]::SourceCopy
    )
}
finally {
    $graphics.Dispose()
}

$output = $source
if ($MaxWidth -gt 0 -and $width -gt $MaxWidth) {
    $scaledHeight = [Math]::Max(1, [int][Math]::Round($height * ($MaxWidth / [double]$width)))
    $output = New-Object System.Drawing.Bitmap($source, (New-Object System.Drawing.Size($MaxWidth, $scaledHeight)))
}

try {
    $output.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
}
finally {
    if (-not [object]::ReferenceEquals($output, $source)) {
        $output.Dispose()
    }
    $source.Dispose()
}
