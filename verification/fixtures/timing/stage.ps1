param(
    [Parameter(Mandatory)][string]$Project
)

$ErrorActionPreference = 'Stop'
$library = (Resolve-Path -LiteralPath "$PSScriptRoot/../../..").Path
$projectPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project)
$libraryPrefix = $library.TrimEnd('\', '/') + '\'
if ($projectPath -eq $library -or $projectPath.StartsWith($libraryPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Use a new project directory outside the checkout.'
}
if (Test-Path -LiteralPath $projectPath) { throw 'The controlled project directory must be new.' }

function Update-Source($path, [regex]$anchor, $replacement) {
    $source = [IO.File]::ReadAllText($path).Replace("`r`n", "`n")
    if ($anchor.Matches($source).Count -ne 1) {
        throw "Expected one anchor in $path for $anchor"
    }
    [IO.File]::WriteAllText($path, $anchor.Replace($source, $replacement))
}

$inputs = @(
    'modules',
    'shaders',
    'tools/build-project.ps1',
    'tools/build-shaders.ps1',
    'examples/external/timing',
    'verification/fixtures/capture',
    'verification/fixtures/renderer_check.jai',
    'verification/fixtures/timing/controlled.jai'
)
foreach ($relative in $inputs) {
    $destination = Join-Path $projectPath $relative
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
    Copy-Item -LiteralPath (Join-Path $library $relative) -Destination $destination -Recurse
}

$probeDir = New-Item -ItemType Directory -Path (Join-Path $projectPath 'modules/timing_probe')
Copy-Item -LiteralPath "$PSScriptRoot/probe.jai" -Destination (Join-Path $probeDir.FullName 'module.jai')

$clock = Join-Path $projectPath 'modules/mrknlib/timing/module.jai'
Update-Source $clock ([regex]::Escape('now_ns :: SDL_GetTicksNS;')) 'now_ns :: probe.ticks;'
Update-Source $clock ([regex]::Escape('SDL_DelayPrecise(clock.period_ns - used);')) 'probe.delay(clock.period_ns - used);'
Update-Source $clock ([regex]::Escape('#import "Extensions/SDL3";')) 'probe :: #import "timing_probe";'

$present = '(?m)^present :: \([^)]*\) -> bool, string, s64 \{$'
$withProbe = @'
$0
    if timing_probe.fail_presentation return false, "Timing probe rejected presentation.", 0;
    defer timing_probe.delay(timing_probe.presentation_delay);
'@
foreach ($backend in 'vulkan', 'd3d12') {
    $renderer = Join-Path $projectPath "modules/mrknlib/$backend/module.jai"
    Update-Source $renderer $present $withProbe
    [IO.File]::AppendAllText($renderer, "`n#scope_file`n`ntiming_probe :: #import `"timing_probe`";`n")
}
