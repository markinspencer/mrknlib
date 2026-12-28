param(
    [Parameter(Mandatory = $true)][string]$Source,
    [ValidateSet('vulkan', 'd3d12')][string]$Backend = 'vulkan',
    [string]$OutputDirectory = (Join-Path $PWD 'build'),
    [string]$Effect,
    [string]$Assets
)

$ErrorActionPreference = 'Stop'
$Backend = $Backend.ToLowerInvariant()

function Test-Within($path, $directory) {
    $prefix = $directory.TrimEnd('\', '/') + '\'
    return $path.Equals($directory, [StringComparison]::OrdinalIgnoreCase) -or
        $path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)
}

function Get-OutputPaths($root, $paths) {
    foreach ($relative in $paths) {
        $item = Get-Item -LiteralPath (Join-Path $root $relative) -Force -ErrorAction SilentlyContinue
        if (!$item) { continue }
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "The package cannot manage a linked path: $($item.FullName)"
        }
        $relative
        if ($item -is [IO.DirectoryInfo]) {
            $children = Get-ChildItem -LiteralPath $item.FullName -Force |
                ForEach-Object { Join-Path $relative $_.Name }
            Get-OutputPaths $root $children
        }
    }
}

function Assert-OwnedPaths($paths, $owned) {
    foreach ($path in $paths) {
        if (!$owned.Contains($path)) { throw "The package would overwrite an unrelated path under ${output}: $path" }
    }
}

function Get-ImportedLibraries($program) {
    $bytes = [IO.File]::ReadAllBytes($program)
    $header = [BitConverter]::ToInt32($bytes, 0x3c)
    $optionalHeader = $header + 24
    $sectionCount = [BitConverter]::ToUInt16($bytes, $header + 6)
    $sectionTable = $optionalHeader + [BitConverter]::ToUInt16($bytes, $header + 20)
    $sections = for ($i = 0; $i -lt $sectionCount; $i++) {
        $entry = $sectionTable + 40 * $i
        [pscustomobject]@{
            Address = [BitConverter]::ToUInt32($bytes, $entry + 12)
            Size = [BitConverter]::ToUInt32($bytes, $entry + 16)
            Offset = [BitConverter]::ToUInt32($bytes, $entry + 20)
        }
    }
    function Get-FileOffset($address) {
        $section = $sections | Where-Object { $address -ge $_.Address -and $address -lt $_.Address + $_.Size }
        [int]($address - $section.Address + $section.Offset)
    }
    $import = Get-FileOffset ([BitConverter]::ToUInt32($bytes, $optionalHeader + 120))
    while ($nameAddress = [BitConverter]::ToUInt32($bytes, $import + 12)) {
        $name = Get-FileOffset $nameAddress
        [Text.Encoding]::ASCII.GetString($bytes, $name, [Array]::IndexOf($bytes, [byte]0, $name) - $name)
        $import += 20
    }
}

function Test-LoadsShaders($program) {
    $bytes = [IO.File]::ReadAllBytes($program)
    $errorOfTheLoadingPath = 'Own shaders need shaderc_shared.dll beside the program.'
    return [Text.Encoding]::GetEncoding(28591).GetString($bytes).Contains($errorOfTheLoadingPath)
}

$root = Split-Path -Parent $PSScriptRoot
$sourceFile = Get-Item -LiteralPath $Source
if ($sourceFile -isnot [IO.FileInfo] -or $sourceFile.Extension -ne '.jai') {
    throw "Supply a Jai entry point with -Source. Received $Source."
}
$exe = $sourceFile.BaseName + '.exe'
$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
if ((Test-Within $output $root) -and !(Test-Within $output "$root\build")) {
    throw "Choose a package output outside the library sources: $output"
}
$shaderArgs = @{ Backend = $Backend }
if ($Effect) {
    $shaderArgs.Effect = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Effect)
}
if (!$PSBoundParameters.ContainsKey('Assets') -and (Test-Path -LiteralPath 'assets' -PathType Container)) {
    $Assets = 'assets'
}
$assetPath = if ($Assets) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Assets) }
$freeTypeNotice = 'FreeType-NOTICE.txt'
$shaderCompiler = @{ Library = 'shaderc_shared.dll'; License = 'shader_compiler\shaderc-LICENSE.txt' }
$shaderTranslator = @{ Library = 'spirv-cross-c-shared.dll'; License = 'shader_translator\spirv-cross-LICENSE.txt' }
$shaderTools = @{ vulkan = @($shaderCompiler); d3d12 = @($shaderCompiler, $shaderTranslator) }
$managed = @($exe, 'SDL3.dll', 'shaders', 'dxil', 'assets', $freeTypeNotice)
$managed += $shaderTools.d3d12 | ForEach-Object { $_.Library; Split-Path -Leaf $_.License }
foreach ($name in $managed) {
    $destination = Join-Path $output $name
    if ((Test-Within $sourceFile.FullName $destination) -or
        ($shaderArgs.Effect -and (Test-Within $shaderArgs.Effect $destination))) {
        throw "The build would overwrite a source file under $destination."
    }
}
if ($assetPath -and ((Test-Within $assetPath $output) -or (Test-Within $output $assetPath))) {
    throw "Choose separate paths for package output and application assets: $output and $assetPath"
}

$hasher = [Security.Cryptography.SHA256]::Create()
try {
    $key = [Text.Encoding]::UTF8.GetBytes($output.TrimEnd('\', '/').ToUpperInvariant())
    $name = 'Local\mrknlib-build-' + [BitConverter]::ToString($hasher.ComputeHash($key))
}
finally {
    $hasher.Dispose()
}
$lock = [Threading.Mutex]::new($false, $name)
try {
    $acquired = $lock.WaitOne(0)
}
catch [Threading.AbandonedMutexException] {
    $acquired = $true
}
if (!$acquired) {
    $lock.Dispose()
    throw "Another build is using $output."
}
$staging = Join-Path $output ('.mrkn-' + [IO.Path]::GetRandomFileName())
$stageCreated = $false
$temporary = $env:TEMP
$otherTemporary = $env:TMP
$libraryPath = $env:LIB
try {
    [IO.Directory]::CreateDirectory($output) | Out-Null
    $owner = Join-Path $output '.mrknlib-project'
    $existing = Get-Item -LiteralPath $owner -Force -ErrorAction SilentlyContinue
    $owned = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    if ($existing) {
        if ($existing -isnot [IO.FileInfo] -or ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "The package cannot use the ownership record at $owner."
        }
        $record = [IO.File]::ReadAllText($owner) | ConvertFrom-Json
        if ($record.executable -cne $exe) {
            throw "The output directory is already reserved by another package: $output"
        }
        foreach ($path in $record.outputs) { [void]$owned.Add($path) }
    }
    Assert-OwnedPaths @(Get-OutputPaths $output $managed) $owned

    $destinationExe = Join-Path $output $exe
    [IO.File]::Delete($destinationExe)
    New-Item -ItemType Directory -Path $staging | Out-Null
    $stageCreated = $true
    $env:TEMP = $staging
    $env:TMP = $staging
    if ($assetPath) {
        $assetSource = Get-Item -LiteralPath $assetPath
        if ($assetSource -isnot [IO.DirectoryInfo]) { throw "Expected an assets directory at $assetPath." }
        Get-OutputPaths $assetSource.Parent.FullName $assetSource.Name | Out-Null
        Copy-Item -LiteralPath $assetPath -Destination (Join-Path $staging 'assets') -Recurse -Force
    }

    $compiler = Get-Command jaic.exe -CommandType Application
    $compilerNative = Join-Path (Split-Path -Parent $compiler.Source) 'native-libs\windows-x64'
    $hasFreeType = Test-Path -LiteralPath (Join-Path $compilerNative 'freetype.lib') -PathType Leaf
    if ($hasFreeType) {
        [IO.File]::WriteAllText((Join-Path $staging $freeTypeNotice),
            "This software is based in part on the work of the FreeType Team (https://freetype.org/).`r`n")
    }
    $libraryPaths = @($libraryPath)
    if ($hasFreeType) { $libraryPaths += $compilerNative }
    $vulkanImport = "$env:VULKAN_SDK\Lib\vulkan-1.lib"
    if ($Backend -eq 'vulkan' -and $env:VULKAN_SDK -and (Test-Path -LiteralPath $vulkanImport -PathType Leaf)) {
        $vulkanLibrary = Join-Path $staging 'vulkan-library'
        New-Item -ItemType Directory -Path $vulkanLibrary | Out-Null
        Copy-Item -LiteralPath $vulkanImport -Destination (Join-Path $vulkanLibrary 'vulkan.lib')
        $libraryPaths += $vulkanLibrary
    }
    Push-Location -LiteralPath $staging
    try {
        $env:LIB = ($libraryPaths | Where-Object { $_ }) -join ';'
        $ErrorActionPreference = 'Continue'
        & $compiler.Source $sourceFile.FullName -import_dir "$root\modules" -exe $exe - "mrkn_backend=$Backend"
        $ErrorActionPreference = 'Stop'
        if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $exe -PathType Leaf)) {
            $vulkanFound = $env:LIB -split ';' | Where-Object { $_ -and (Test-Path -LiteralPath "$_\vulkan.lib") }
            $advice = if ($Backend -eq 'vulkan' -and !$vulkanFound) { ' There is no vulkan.lib. Set VULKAN_SDK to the folder of the Vulkan SDK.' }
            throw "$Backend build failed for $($sourceFile.FullName).$advice"
        }
    }
    finally {
        $env:LIB = $libraryPath
        Pop-Location
    }
    $imports = @(Get-ImportedLibraries (Join-Path $staging $exe))
    $sdl = Join-Path $staging 'SDL3.dll'
    if ($imports -notcontains 'SDL3.dll') {
        [IO.File]::Delete($sdl)
    }
    elseif (!(Test-Path -LiteralPath $sdl -PathType Leaf)) {
        throw 'Jacket did not copy SDL3.dll. Set JAIC_NATIVE_LIBS to the SDL3 lib\x64 folder.'
    }
    $graphicsLibrary = @{ vulkan = 'vulkan-1.dll'; d3d12 = 'd3d12.dll' }[$Backend]
    if ($imports -contains $graphicsLibrary) {
        & "$PSScriptRoot\build-shaders.ps1" @shaderArgs -OutputDirectory $staging
    }
    if (Test-LoadsShaders (Join-Path $staging $exe)) {
        foreach ($tool in $shaderTools[$Backend]) {
            $toolLibrary = "$env:VULKAN_SDK\Bin\$($tool.Library)"
            if (!$env:VULKAN_SDK -or !(Test-Path -LiteralPath $toolLibrary -PathType Leaf)) {
                throw "This program loads its own shaders and needs $($tool.Library). Set VULKAN_SDK to the folder of the Vulkan SDK."
            }
            Copy-Item -LiteralPath $toolLibrary -Destination $staging
            Copy-Item -LiteralPath "$root\modules\mrknlib\$($tool.License)" -Destination $staging
        }
    }

    $previous = @(Get-OutputPaths $output $managed)
    Assert-OwnedPaths $previous $owned
    $builtPaths = @(Get-OutputPaths $staging $managed)
    $record = @{ executable = $exe; outputs = @($previous + $builtPaths | Select-Object -Unique) }
    $stagedRecord = Join-Path $staging '.mrknlib-project'
    [IO.File]::WriteAllText($stagedRecord, ($record | ConvertTo-Json))
    if ($existing) { [IO.File]::Replace($stagedRecord, $owner, (Join-Path $staging "previous-record")) }
    else { [IO.File]::Move($stagedRecord, $owner) }

    $retired = Join-Path $staging 'previous'
    [IO.Directory]::CreateDirectory($retired) | Out-Null
    foreach ($name in $managed) {
        $destination = Join-Path $output $name
        $built = Join-Path $staging $name
        if (Test-Path -LiteralPath $destination) {
            Move-Item -LiteralPath $destination -Destination (Join-Path $retired $name)
        }
        if ($name -ne $exe -and (Test-Path -LiteralPath $built)) {
            Move-Item -LiteralPath $built -Destination $destination
        }
    }
    $record.outputs = $builtPaths
    [IO.File]::WriteAllText($stagedRecord, ($record | ConvertTo-Json))
    [IO.File]::Replace($stagedRecord, $owner, (Join-Path $staging "previous-record"))
    [IO.File]::Move((Join-Path $staging $exe), $destinationExe)
    Write-Output "$Backend package $destinationExe"
}
finally {
    $env:TEMP = $temporary
    $env:TMP = $otherTemporary
    try {
        if ($stageCreated -and (Test-Path -LiteralPath $staging)) {
            $resolvedStage = (Resolve-Path -LiteralPath $staging).Path
            if (!(Test-Within $resolvedStage $output) -or $resolvedStage -eq $output) {
                throw "Refusing to remove a staging path outside $output"
            }
            Remove-Item -LiteralPath $resolvedStage -Recurse -Force
        }
    }
    finally {
        $lock.ReleaseMutex()
        $lock.Dispose()
    }
}
