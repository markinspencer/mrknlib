$runtimeLibrary = '^(vcruntime|msvcp|msvcr|vccorlib|concrt|vcomp|vcamp|mfcm?|atl)\d'
$functionsOfTheStartCode = '__C_specific_handler', '__current_exception', '__current_exception_context'
$functionsWithoutSharedState = 'memchr', 'memcmp', 'memcpy', 'memmove', 'memset', 'strchr', 'strrchr', 'strstr',
    'wcschr', 'wcsrchr', 'wcsstr', '__intrinsic_setjmp', 'longjmp'
$librariesOfWindows = 'advapi32.dll', 'd3d12.dll', 'dbghelp.dll', 'dcomp.dll', 'dxgi.dll', 'gdi32.dll', 'imm32.dll', 'kernel32.dll',
    'ole32.dll', 'oleaut32.dll', 'setupapi.dll', 'shell32.dll', 'user32.dll', 'version.dll', 'vulkan-1.dll', 'winmm.dll'
$objectEndings = @('.o', '.o.cold.o') + (1..[Environment]::ProcessorCount | ForEach-Object { ".o.$_.o" })
$optionsOfTheCompiler = '/NOLOGO', '/Brepro', '/SUBSYSTEM:CONSOLE', '/STACK:8388608', '/DEBUG', '/INCREMENTAL:NO', '/OPT:REF'
$runtimeInsideTheProgram = 'libcmt.lib', 'libvcruntime.lib', 'ucrt.lib', 'vcruntime.lib', '/NODEFAULTLIB:libucrt.lib'

function Read-Program($path) {
    $bytes = [IO.File]::ReadAllBytes($path)
    $header = [BitConverter]::ToInt32($bytes, 0x3c)
    $optionalHeader = $header + 24
    $sectionCount = [BitConverter]::ToUInt16($bytes, $header + 6)
    $sectionTable = $optionalHeader + [BitConverter]::ToUInt16($bytes, $header + 20)
    $sections = for ($i = 0; $i -lt $sectionCount; $i++) {
        $entry = $sectionTable + 40 * $i
        @{
            Address = [BitConverter]::ToUInt32($bytes, $entry + 12)
            Size = [BitConverter]::ToUInt32($bytes, $entry + 16)
            Offset = [BitConverter]::ToUInt32($bytes, $entry + 20)
        }
    }
    @{ Bytes = $bytes; Header = $header; Directories = $optionalHeader + 112; Sections = $sections }
}

function Read-Number($program, $offset) {
    [BitConverter]::ToUInt32($program.Bytes, $offset)
}

function Get-FileOffset($program, $address) {
    foreach ($section in $program.Sections) {
        if ($address -ge $section.Address -and $address -lt $section.Address + $section.Size) {
            return [int]($address - $section.Address + $section.Offset)
        }
    }
    throw "The program has no data at address $address."
}

function Read-Text($program, $address) {
    $start = Get-FileOffset $program $address
    $end = [Array]::IndexOf($program.Bytes, [byte]0, $start)
    [Text.Encoding]::ASCII.GetString($program.Bytes, $start, $end - $start)
}

function Get-Directory($program, $index) {
    $entry = $program.Directories + 8 * $index
    $address = Read-Number $program $entry
    if ($address) {
        @{ Offset = Get-FileOffset $program $address; Size = Read-Number $program ($entry + 4) }
    }
}

function Get-Imports($program) {
    $loadedAtStart = @{ AtStart = $true; Directory = Get-Directory $program 1; EntrySize = 20; Name = 12; Functions = 0 }
    $loadedOnFirstCall = @{ AtStart = $false; Directory = Get-Directory $program 13; EntrySize = 32; Name = 4; Functions = 16 }
    foreach ($table in $loadedAtStart, $loadedOnFirstCall | Where-Object { $_.Directory }) {
        $entry = $table.Directory.Offset
        while ($name = Read-Number $program ($entry + $table.Name)) {
            [pscustomobject]@{
                AtStart = $table.AtStart
                Library = Read-Text $program $name
                Functions = Read-Number $program ($entry + $table.Functions)
            }
            $entry += $table.EntrySize
        }
    }
}

function Get-ImportedFunctions($program, $import) {
    $entry = Get-FileOffset $program $import.Functions
    while ($function = [BitConverter]::ToInt64($program.Bytes, $entry)) {
        if ($function -lt 0) { "number $($function -band 0xffff)" }
        else { Read-Text $program ($function + 2) }
        $entry += 8
    }
}

function Get-RuntimeFiles($program) {
    (Get-Imports $program).Library | Where-Object { $_ -match $runtimeLibrary } | Select-Object -Unique
}

function Get-BytesWithoutFingerprint($program) {
    $symbolFile, $reproducibleHash = 2, 16
    $bytes = $program.Bytes.Clone()
    [Array]::Clear($bytes, $program.Header + 8, 4)
    $exports = Get-Directory $program 0
    if ($exports) { [Array]::Clear($bytes, $exports.Offset + 4, 4) }
    $debug = Get-Directory $program 6
    for ($entry = $debug.Offset; $entry -lt $debug.Offset + $debug.Size; $entry += 28) {
        [Array]::Clear($bytes, $entry + 4, 4)
        $kind = Read-Number $program ($entry + 12)
        $size = Read-Number $program ($entry + 16)
        $data = Read-Number $program ($entry + 24)
        if ($kind -eq $symbolFile) { [Array]::Clear($bytes, $data + 4, 20) }
        if ($kind -eq $reproducibleHash) { [Array]::Clear($bytes, $data, $size) }
    }
    , $bytes
}

function Test-SameProgram($one, $other) {
    [Linq.Enumerable]::SequenceEqual([byte[]](Get-BytesWithoutFingerprint $one), [byte[]](Get-BytesWithoutFingerprint $other))
}

function Test-SharesNoState($program, $package) {
    $imports = @(Get-Imports $program)
    $ownLibraries = $imports.Library | Where-Object { $_ -notmatch "$runtimeLibrary|^api-ms-win-crt-|^SDL3\.dll$" } |
        Where-Object { $_ -notin $librariesOfWindows -or (Test-Path -LiteralPath (Join-Path $package $_)) }
    $runtime = $imports | Where-Object { $_.Library -match $runtimeLibrary }
    $sharing = $runtime | ForEach-Object { Get-ImportedFunctions $program $_ } |
        Where-Object { $_ -cnotin $functionsOfTheStartCode + $functionsWithoutSharedState }
    !($ownLibraries -or ($runtime.Library -ne 'VCRUNTIME140.dll') -or $sharing)
}

function Get-MicrosoftLinker {
    $name = if ($env:JAIC_LINKER) { $env:JAIC_LINKER } else { 'link.exe' }
    Get-Command $name -CommandType Application -All |
        Where-Object { $_.FileVersionInfo.CompanyName -eq 'Microsoft Corporation' } |
        Select-Object -First 1 -ExpandProperty Source
}

function Start-LinkRecording($staging, $exe) {
    $linker = Get-MicrosoftLinker
    $ownSettings = $env:LINK + $env:_LINK_
    if ($ownSettings -or !$linker) { return }
    $folder = Join-Path $staging 'link'
    New-Item -ItemType Directory -Path $folder | Out-Null
    foreach ($ending in $objectEndings) {
        [IO.File]::Create("$folder\kept$ending").Dispose()
        New-Item -ItemType HardLink -Path "$staging\$exe$ending" -Value "$folder\kept$ending" | Out-Null
    }
    @{ Linker = $linker; Options = '-link_arg', "/LINKREPROFULLPATHRSP:$folder\inputs.rsp" }
}

function Invoke-Linker($linker, $sourceFolder, $arguments) {
    Push-Location -LiteralPath $sourceFolder
    try { & $linker @arguments | Out-Null }
    finally { Pop-Location }
    if ($LASTEXITCODE -ne 0) { throw "The linker stopped with exit code $LASTEXITCODE." }
}

function Remove-RuntimeFiles($linker, $staging, $exe, $sourceFolder) {
    $first = Read-Program "$staging\$exe"
    if (!(Test-SharesNoState $first (Split-Path -Parent $staging))) { return }

    $folder = Join-Path $staging 'link'
    foreach ($ending in $objectEndings) {
        Move-Item -LiteralPath "$folder\kept$ending" -Destination "$staging\$exe$ending" -Force
    }
    $inputs = Get-Content -LiteralPath "$folder\inputs.rsp" | Where-Object { $_ -notmatch '^"/natvis:' }
    Set-Content -LiteralPath "$folder\inputs.rsp" -Value $inputs -Encoding Unicode
    $debugFile = "$staging\$([IO.Path]::GetFileNameWithoutExtension($exe)).pdb"
    $link = $optionsOfTheCompiler + "/PDB:$debugFile" + "/OUT:$folder\$exe" + "@$folder\inputs.rsp"

    Invoke-Linker $linker $sourceFolder $link
    if (!(Test-SameProgram $first (Read-Program "$folder\$exe"))) { return }
    Invoke-Linker $linker $sourceFolder ($link + $runtimeInsideTheProgram)
    if (Get-RuntimeFiles (Read-Program "$folder\$exe")) { return }
    Move-Item -LiteralPath "$folder\$exe" -Destination "$staging\$exe" -Force
}
