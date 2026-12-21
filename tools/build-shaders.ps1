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

$root = Split-Path -Parent $PSScriptRoot
$output = "$root\build\shaders"
$stages = @(
    @{ Name = 'vertex'; File = 'rectangle.vert'; Profile = 'vs_6_0' }
    @{ Name = 'fragment'; File = 'rectangle.frag'; Profile = 'ps_6_0' }
    @{ Name = 'vertex'; File = 'sprite.vert'; Profile = 'vs_6_0' }
    @{ Name = 'fragment'; File = 'sprite.frag'; Profile = 'ps_6_0' }
)

[IO.Directory]::CreateDirectory($output) | Out-Null
foreach ($stage in $stages) {
    [IO.File]::Delete("$output\$($stage.File).spv")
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

try {
    foreach ($stage in $stages) {
        $source = "$root\shaders\$($stage.File).hlsl"
        $temp = "$output\$($stage.File).spv.tmp"
        [IO.File]::Delete($temp)
        $flags = $options + @('-T', $stage.Profile, $source, '-Fo', $temp)
        Write-Output "$($stage.Name) dxc $flags"
        & $dxc @flags
        if ($LASTEXITCODE -ne 0 -or ![IO.File]::Exists($temp)) {
            throw "DXC failed to compile the $($stage.Name) shader $source"
        }
        & $validator --target-env $target $temp
        if ($LASTEXITCODE -ne 0) {
            throw "SPIR-V validation failed for the $($stage.Name) shader $source"
        }
    }

    foreach ($stage in $stages) {
        $module = "$output\$($stage.File).spv"
        [IO.File]::Move("$module.tmp", $module)
        Write-Output "Validated $module"
    }
}
catch {
    foreach ($stage in $stages) {
        [IO.File]::Delete("$output\$($stage.File).spv")
    }
    throw
}
finally {
    foreach ($stage in $stages) {
        [IO.File]::Delete("$output\$($stage.File).spv.tmp")
    }
}
