param([string]$Effect = "$PSScriptRoot\..\shaders\tint.hlsl")

$ErrorActionPreference = 'Stop'

function Find-ShaderTool($name) {
    $paths = @(
        if ($env:VULKAN_SDK) { "$env:VULKAN_SDK\Bin\$name" }
        $name
    )
    Get-Command $paths -All -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty Source -Unique
}

function Find-SpirvCompiler($directory, $flags) {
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
            Write-Warning "Skipping $dxc. SPIR-V compilation failed."
        }
        throw 'No DXC compiled SPIR-V. Set VULKAN_SDK or add the Vulkan SDK Bin folder to PATH.'
    }
    finally {
        [IO.File]::Delete($source)
        [IO.File]::Delete($probe)
    }
}

function Assert-EffectInterface($listing, $descriptorCount) {
    $assembly = Get-Content -LiteralPath $listing
    $bindings = @($assembly -match '^\s*OpDecorate\s+\S+\s+(Binding|DescriptorSet)\s+')
    if ($bindings.Count -ne 2 * $descriptorCount -or ($bindings -notmatch '\s0\s*$')) {
        throw "Incompatible binding in $Effect. Effects cannot declare descriptors. $bindings"
    }
    $capabilities = @($assembly -match '^\s*Op(Capability|Extension) ')
    if ($capabilities.Count -ne 1 -or $capabilities[0].Trim() -ne 'OpCapability Shader') {
        throw "Unsupported SPIR-V features in $Effect. $capabilities"
    }
}

function Build-ShaderSet($stages, $flags) {
    try {
        foreach ($stage in $stages) {
            $isEffect = $stage.ContainsKey('Descriptors')
            $source = "$root\shaders\$($stage.Module.Replace('.effect.', '.')).hlsl"
            $temp = "$output\$($stage.Module).spv.tmp"
            $arguments = $flags + @('-T', $stage.Profile, $source, '-Fo', $temp)
            if ($isEffect) {
                $arguments += '-Fc', "$temp.txt"
            }
            Write-Output "$($stage.Name) dxc $arguments"
            & $dxc @arguments
            if ($LASTEXITCODE -ne 0 -or ![IO.File]::Exists($temp)) {
                if ($isEffect) {
                    throw "DXC failed to compile $Effect. Define float4 effect(float4 color, float4 parameters)."
                }
                throw "DXC failed to compile the $($stage.Name) shader $source"
            }
            & $validator --target-env $target $temp
            if ($LASTEXITCODE -ne 0) {
                throw "SPIR-V validation failed for the $($stage.Name) shader $source"
            }
            if ($isEffect) {
                Assert-EffectInterface "$temp.txt" $stage.Descriptors
            }
        }
        foreach ($stage in $stages) {
            $module = "$output\$($stage.Module).spv"
            [IO.File]::Move("$module.tmp", $module)
            Write-Output "Validated $module"
        }
    }
    catch {
        foreach ($stage in $stages) {
            [IO.File]::Delete("$output\$($stage.Module).spv")
        }
        throw
    }
    finally {
        foreach ($stage in $stages) {
            [IO.File]::Delete("$output\$($stage.Module).spv.tmp")
            [IO.File]::Delete("$output\$($stage.Module).spv.tmp.txt")
        }
    }
}

$root = Split-Path -Parent $PSScriptRoot
$output = "$root\build\shaders"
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
$effects = @(
    @{ Name = 'fragment'; Module = 'rectangle.effect.frag'; Profile = 'ps_6_0'; Descriptors = 0 }
    @{ Name = 'fragment'; Module = 'sprite.effect.frag'; Profile = 'ps_6_0'; Descriptors = 1 }
)

[IO.Directory]::CreateDirectory($output) | Out-Null
$header = "$output\mrkn-effect.hlsli.tmp"
$manifest = "$output\effects.sha256"
[IO.File]::Delete($manifest)
[IO.File]::Delete($header)
foreach ($stage in $effects + $defaults) {
    [IO.File]::Delete("$output\$($stage.Module).spv")
    [IO.File]::Delete("$output\$($stage.Module).spv.tmp")
    [IO.File]::Delete("$output\$($stage.Module).spv.tmp.txt")
}

$validator = Find-ShaderTool spirv-val.exe | Select-Object -First 1
if (!$validator) {
    throw 'Missing spirv-val.exe. Set VULKAN_SDK or add the Vulkan SDK Bin folder to PATH.'
}

$target = 'vulkan1.0'
$options = '-spirv', "-fspv-target-env=$target", '-E', 'main'
$dxc = Find-SpirvCompiler $output $options
Write-Output "Selected $dxc"
& $dxc --version
if ($LASTEXITCODE -ne 0) { throw "Cannot read the DXC version from $dxc" }

Build-ShaderSet $defaults $options
$Effect = (Get-Item -LiteralPath $Effect).FullName
Write-Output "Effect $Effect"
$content = [IO.File]::ReadAllText($Effect)
if ($content.Contains('#')) { throw "Use one effect source without preprocessor directives in $Effect" }
$sha = [Security.Cryptography.SHA256]::Create()
try {
    [IO.File]::WriteAllText($header, "#line 1 `"$($Effect.Replace('\', '/'))`"`n$content")
    Build-ShaderSet $effects ($options + @('-D', 'MRKN_EFFECT', '-I', $output, '-fspv-preserve-bindings', '-WX'))
    $hashes = foreach ($stage in $effects) {
        $sha.ComputeHash([IO.File]::ReadAllBytes("$output\$($stage.Module).spv"))
    }
    [IO.File]::WriteAllBytes($manifest, $hashes)
}
catch {
    [IO.File]::Delete($manifest)
    foreach ($stage in $effects) {
        [IO.File]::Delete("$output\$($stage.Module).spv")
    }
    throw
}
finally {
    $sha.Dispose()
    [IO.File]::Delete($header)
}
