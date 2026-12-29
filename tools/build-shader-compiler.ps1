param([Parameter(Mandatory = $true)][string]$WorkDirectory)

$ErrorActionPreference = 'Stop'

function Invoke-Tool($program) {
    & $program @args
    if ($LASTEXITCODE) { throw "$program failed with exit code $LASTEXITCODE" }
}

function Get-Source($directory, $repository, $commit) {
    Invoke-Tool git init --quiet $directory
    Invoke-Tool git -C $directory config core.autocrlf false
    Invoke-Tool git -C $directory config core.abbrev 40
    Invoke-Tool git -C $directory fetch --quiet --no-tags --depth 1 "https://github.com/$repository.git" $commit
    Invoke-Tool git -C $directory checkout --quiet --force --detach $commit
}

function Build-Library($build, $target, $options) {
    $env:CXXFLAGS = "/experimental:deterministic /pathmap:`"$build`"=."
    Invoke-Tool cmake --fresh -G Ninja -S "$build\source" -B $build '-DCMAKE_BUILD_TYPE=Release' '-DCMAKE_C_COMPILER=cl' '-DCMAKE_CXX_COMPILER=cl' `
        '-DCMAKE_POLICY_DEFAULT_CMP0091=NEW' '-DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded' '-DCMAKE_SHARED_LINKER_FLAGS=/Brepro /INCREMENTAL:NO' @options
    Invoke-Tool cmake --build $build --target $target
}

$work = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($WorkDirectory)
$shaderc = "$work\shaderc"
$thirdParty = "$shaderc\source\third_party"
$spirvCross = "$work\spirv-cross"
Get-Source "$shaderc\source" google/shaderc a990be083b48bd2357fe0c2db553ca92ac125494
Get-Source "$thirdParty\glslang" KhronosGroup/glslang d1af4663be4afac702c852479b233a93272165b9
Get-Source "$thirdParty\spirv-tools" KhronosGroup/SPIRV-Tools bae21b0eccf2959ae63addd37723403a30eb1070
Get-Source "$thirdParty\spirv-headers" KhronosGroup/SPIRV-Headers fb1379425b16e58dcbdda7be0f8604a7f5cdce78
Get-Source "$spirvCross\source" KhronosGroup/SPIRV-Cross 9386697ee5848b5244ebd39009568822a9d915bb

$env:SOURCE_DATE_EPOCH = '0'
$env:TZ = 'UTC0'
Build-Library $shaderc shaderc_shared @(
    '-DSHADERC_SKIP_TESTS=ON', '-DSHADERC_SKIP_EXAMPLES=ON', '-DSHADERC_SKIP_EXECUTABLES=ON', '-DSHADERC_SKIP_COPYRIGHT_CHECK=ON',
    '-DSHADERC_ENABLE_HLSL=OFF')
Build-Library $spirvCross spirv-cross-c-shared @(
    '-DSPIRV_CROSS_SHARED=ON', '-DSPIRV_CROSS_STATIC=OFF', '-DSPIRV_CROSS_CLI=OFF', '-DSPIRV_CROSS_ENABLE_TESTS=OFF',
    '-DSPIRV_CROSS_ENABLE_MSL=OFF', '-DSPIRV_CROSS_ENABLE_CPP=OFF', '-DSPIRV_CROSS_ENABLE_REFLECT=OFF')

Get-FileHash "$shaderc\libshaderc\shaderc_shared.dll", "$spirvCross\spirv-cross-c-shared.dll"
