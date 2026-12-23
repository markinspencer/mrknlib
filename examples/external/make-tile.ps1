param([string]$OutputDirectory = $PWD.Path)

$ErrorActionPreference = 'Stop'
$directory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
[IO.Directory]::CreateDirectory($directory) | Out-Null
$path = Join-Path $directory 'tile.bmp'
if (Test-Path -LiteralPath $path) { throw 'Choose a project folder without an existing tile.bmp.' }
Add-Type -AssemblyName System.Drawing
$tile = [System.Drawing.Bitmap]::new(2, 2, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
try {
    $tile.SetPixel(0, 0, [System.Drawing.Color]::FromArgb(255, 229, 148))
    $tile.SetPixel(1, 0, [System.Drawing.Color]::FromArgb(251, 113, 101))
    $tile.SetPixel(0, 1, [System.Drawing.Color]::FromArgb(65, 139, 213))
    $tile.SetPixel(1, 1, [System.Drawing.Color]::FromArgb(65, 211, 175))
    $tile.Save($path, [System.Drawing.Imaging.ImageFormat]::Bmp)
} finally {
    $tile.Dispose()
}
