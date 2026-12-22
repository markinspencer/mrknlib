$ErrorActionPreference = "Stop"
$python = Join-Path $PSScriptRoot "..\verification\.venv\Scripts\python.exe"
if (!(Test-Path -LiteralPath $python)) {
    $python = (Get-Command python -CommandType Application | Select-Object -First 1).Source
}
& $python -B (Join-Path $PSScriptRoot "workflow.py") @args
exit $LASTEXITCODE
