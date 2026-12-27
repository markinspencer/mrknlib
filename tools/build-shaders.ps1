param(
    [string]$Effect = "$PSScriptRoot\..\shaders\tint.hlsl",
    [ValidateSet('vulkan', 'd3d12')][string]$Backend = 'vulkan',
    [string]$OutputDirectory = (Join-Path $PWD "build")
)

$ErrorActionPreference = 'Stop'
$Backend = $Backend.ToLowerInvariant()

function Find-ShaderTool($name) {
    $paths = @(
        if ($env:VULKAN_SDK) { "$env:VULKAN_SDK\Bin\$name" }
        $name
    )
    Get-Command $paths -All -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty Source -Unique
}

function Find-ShaderCompiler($directory, $flags) {
    $probe = "$directory\$([IO.Path]::GetRandomFileName())"
    $source = "$probe.hlsl"
    try {
        [IO.File]::WriteAllText($source, 'float4 main() : SV_Target0 { return 0; }')
        foreach ($dxc in Find-ShaderTool dxc.exe) {
            [IO.File]::Delete($probe)
            & $dxc @flags -T ps_6_0 $source -Fo $probe | Out-Host
            if ($LASTEXITCODE -eq 0 -and [IO.File]::Exists($probe)) {
                return $dxc
            }
            Write-Warning "Skipping $dxc. $format compilation failed."
        }
        throw "No DXC compiled $format. Add a compatible dxc.exe to PATH or set VULKAN_SDK."
    }
    finally {
        [IO.File]::Delete($source)
        [IO.File]::Delete($probe)
    }
}

function Assert-SpirvEffect($listing, $descriptorCount) {
    $assembly = Get-Content -LiteralPath $listing
    $bindings = @($assembly -match '^\s*OpDecorate\s+\S+\s+(Binding|DescriptorSet)\s+')
    if ($bindings.Count -ne 2 * $descriptorCount -or ($bindings -notmatch '\s0\s*$')) {
        throw "$Backend ($format): Incompatible binding in $Effect. Effects cannot declare descriptors. $bindings"
    }
    $capabilities = @($assembly -match '^\s*Op(Capability|Extension) ') | ForEach-Object { $_.Trim() }
    $needed = @('OpCapability Shader')
    if ($descriptorCount) { $needed += 'OpCapability ImageQuery' }
    if (Compare-Object $needed $capabilities) {
        throw "${Backend}: Unsupported SPIR-V features in $Effect. $capabilities"
    }
}

function Assert-DxilEffect($assembly, $sprite) {
    $table = [Array]::IndexOf($assembly, '; Resource Bindings:')
    if ($table -lt 0) { throw "Cannot inspect the DXIL resource bindings for $Effect" }
    $rows = $false
    for ($i = $table + 1; $i -lt $assembly.Count; $i++) {
        $line = $assembly[$i]
        if (!$rows) {
            $rows = $line -match '^; -+ '
            continue
        }
        if ($line -eq ';') { return }
        if ($line -cmatch '^; constants\s+cbuffer\s+.*\s+cb0\s+1\s*$') { continue }
        if ($sprite -and $line -cmatch '^; TextureParameters\s+cbuffer\s+.*\s+cb1\s+1\s*$') { continue }
        if ($sprite -and $line -cmatch '^; image\s+texture\s+.*\s+t0\s+1\s*$') { continue }
        throw "$Backend ($format): Incompatible binding in $Effect. Effects cannot declare resources. $line"
    }
    throw "Incomplete DXIL resource listing for $Effect"
}

function Build-ShaderSet($stages, $flags, $manifest) {
    try {
        foreach ($stage in $stages) {
            $isEffect = $stage.ContainsKey('Descriptors')
            $source = "$root\shaders\$($stage.Module.Replace('.effect.', '.')).hlsl"
            $temp = "$output\$($stage.Module).$extension.tmp"
            $arguments = $flags + @('-T', $stage.Profile, $source, '-Fo', $temp)
            if ($isEffect -and $vulkan) {
                $arguments += '-Fc', "$temp.txt"
            }
            Write-Output "$($stage.Name) dxc $arguments"
            & $dxc @arguments
            if ($LASTEXITCODE -ne 0 -or ![IO.File]::Exists($temp)) {
                if ($isEffect) {
                    throw "$Backend ($format): DXC failed to compile $Effect for $($stage.Module).$extension. Define float4 effect(float4 color, float4 parameters)."
                }
                throw "$Backend ($format): DXC failed to compile the $($stage.Name) shader $source"
            }
            if ($vulkan) {
                & $validator --target-env $target $temp
                if ($LASTEXITCODE) { throw "$Backend SPIR-V validation failed for the $($stage.Name) shader $source" }
                if ($isEffect) { Assert-SpirvEffect "$temp.txt" $stage.Descriptors }
            } else {
                $assembly = & $dxc -dumpbin $temp
                if ($LASTEXITCODE -or !$assembly) { throw "${Backend}: Cannot read DXIL for the $($stage.Name) shader $source" }
                if ($isEffect) { Assert-DxilEffect $assembly $stage.Descriptors }
            }
        }
        foreach ($stage in $stages) {
            $module = "$output\$($stage.Module).$extension"
            [IO.File]::Move("$module.tmp", $module)
            Write-Output "Validated $module"
        }
        if ($manifest) {
            $sha = [Security.Cryptography.SHA256]::Create()
            try {
                $hashes = foreach ($stage in $stages) {
                    $sha.ComputeHash([IO.File]::ReadAllBytes("$output\$($stage.Module).$extension"))
                }
                [IO.File]::WriteAllBytes($manifest, $hashes)
            } finally {
                $sha.Dispose()
            }
        }
    }
    catch {
        if ($manifest) { [IO.File]::Delete($manifest) }
        foreach ($stage in $stages) {
            [IO.File]::Delete("$output\$($stage.Module).$extension")
        }
        throw
    }
    finally {
        foreach ($stage in $stages) {
            [IO.File]::Delete("$output\$($stage.Module).$extension.tmp")
            [IO.File]::Delete("$output\$($stage.Module).$extension.tmp.txt")
        }
    }
}

$root = Split-Path -Parent $PSScriptRoot
$package = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$vulkan = $Backend -eq 'vulkan'
if ($vulkan) {
    $format = 'SPIR-V'
    $extension = 'spv'
    $output = Join-Path $package "shaders"
    $target = 'vulkan1.0'
    $options = '-spirv', "-fspv-target-env=$target", '-E', 'main', '-Vi'
} else {
    $format = 'DXIL'
    $extension = 'dxil'
    $output = Join-Path $package "dxil"
    $options = '-E', 'main', '-Vi', '-WX'
}
$defaults = @(
    @{ Name = 'vertex'; Module = 'rectangle.vert'; Profile = 'vs_6_0' }
    @{ Name = 'fragment'; Module = 'rectangle.frag'; Profile = 'ps_6_0' }
    @{ Name = 'vertex'; Module = 'sprite.vert'; Profile = 'vs_6_0' }
    @{ Name = 'fragment'; Module = 'sprite.frag'; Profile = 'ps_6_0' }
    @{ Name = 'vertex'; Module = 'triangle.vert'; Profile = 'vs_6_0' }
    @{ Name = 'fragment'; Module = 'triangle.frag'; Profile = 'ps_6_0' }
    @{ Name = 'vertex'; Module = 'mesh.vert'; Profile = 'vs_6_0' }
    @{ Name = 'vertex'; Module = 'instances.vert'; Profile = 'vs_6_0' }
    @{ Name = 'fragment'; Module = 'mesh.frag'; Profile = 'ps_6_0' }
)
$lighting = @(
    @{ Name = 'vertex'; Module = 'lit_mesh.vert'; Profile = 'vs_6_0' }
    @{ Name = 'fragment'; Module = 'lit_mesh.frag'; Profile = 'ps_6_0' }
)
$filtering = @(
    @{ Name = 'fragment'; Module = 'mesh.filtered.frag'; Profile = 'ps_6_0' }
    @{ Name = 'fragment'; Module = 'lit_mesh.filtered.frag'; Profile = 'ps_6_0' }
)
$vertexColors = @(
    @{ Name = 'vertex'; Module = 'colored_mesh.vert'; Profile = 'vs_6_0' }
    @{ Name = 'vertex'; Module = 'colored_instances.vert'; Profile = 'vs_6_0' }
    @{ Name = 'fragment'; Module = 'colored_mesh.frag'; Profile = 'ps_6_0' }
    @{ Name = 'fragment'; Module = 'colored_mesh.filtered.frag'; Profile = 'ps_6_0' }
)
$effects = @(
    @{ Name = 'fragment'; Module = 'rectangle.effect.frag'; Profile = 'ps_6_0'; Descriptors = 0 }
    @{ Name = 'fragment'; Module = 'sprite.effect.frag'; Profile = 'ps_6_0'; Descriptors = 1 }
)

$hasher = [Security.Cryptography.SHA256]::Create()
try {
    $key = [Text.Encoding]::UTF8.GetBytes($package.TrimEnd('\', '/').ToUpperInvariant())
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
    throw "Another build is using $package."
}
try {
    [IO.Directory]::CreateDirectory($output) | Out-Null
    $header = "$output\mrkn-effect.hlsli.tmp"
    $effectManifest = "$output\effects.sha256"
    $defaultManifest = "$output\defaults.sha256"
    $lightingManifest = "$output\lighting.sha256"
    $filteringManifest = "$output\filtering.sha256"
    $vertexColorManifest = "$output\vertex-colors.sha256"
    [IO.File]::Delete($lightingManifest)
    [IO.File]::Delete($filteringManifest)
    [IO.File]::Delete($vertexColorManifest)
    [IO.File]::Delete($effectManifest)
    [IO.File]::Delete($defaultManifest)
    [IO.File]::Delete($header)
    foreach ($stage in $effects + $defaults + $lighting + $filtering + $vertexColors) {
        [IO.File]::Delete("$output\$($stage.Module).$extension")
        [IO.File]::Delete("$output\$($stage.Module).$extension.tmp")
        [IO.File]::Delete("$output\$($stage.Module).$extension.tmp.txt")
    }

    if ($vulkan) {
        $validator = Find-ShaderTool spirv-val.exe | Select-Object -First 1
        if (!$validator) {
            throw 'Missing spirv-val.exe. Set VULKAN_SDK or add the Vulkan SDK Bin folder to PATH.'
        }
    }

    $dxc = Find-ShaderCompiler $output $options
    Write-Output "Selected $dxc"
    & $dxc --version
    if ($LASTEXITCODE -ne 0) { throw "Cannot read the DXC version from $dxc" }

    Build-ShaderSet $defaults $options $defaultManifest
    Build-ShaderSet $lighting $options $lightingManifest
    Build-ShaderSet $filtering $options $filteringManifest
    Build-ShaderSet $vertexColors $options $vertexColorManifest
    if (!(Test-Path -LiteralPath $Effect -PathType Leaf)) { throw "$Backend ($format): cannot read effect source $Effect" }
    $Effect = (Get-Item -LiteralPath $Effect).FullName
    Write-Output "Effect $Effect"
    $content = [IO.File]::ReadAllText($Effect)
    if ($content.Contains('#')) { throw "$Backend ($format): Use one effect source without preprocessor directives in $Effect" }
    try {
        [IO.File]::WriteAllText($header, "#line 1 `"$($Effect.Replace('\', '/'))`"`n$content")
        $effectOptions = $options + @('-D', 'MRKN_EFFECT', '-I', $output)
        if ($vulkan) { $effectOptions += '-fspv-preserve-bindings', '-WX' }
        Build-ShaderSet $effects $effectOptions $effectManifest
    }
    finally {
        [IO.File]::Delete($header)
    }
}
finally {
    $lock.ReleaseMutex()
    $lock.Dispose()
}
