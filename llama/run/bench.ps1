#Requires -Version 7.0

# PowerShell counterpart of bench.sh.
#
# Deliberately has no param() block, for the reason given in server.ps1.
#
#   .\bench.ps1                       loads .env.bench
#   .\bench.ps1 .env.other            loads .env.other
#   .\bench.ps1 .env.other -p 512     loads .env.other, appends the flags
#   .\bench.ps1 -p 512                loads .env.bench, appends the flags

$ErrorActionPreference = 'Stop'

$runDir = $PSScriptRoot
$repoRoot = (Resolve-Path (Join-Path $runDir '..' '..')).Path

$rest = @($args)
$envName = '.env.bench'

if ($rest.Count -gt 0 -and -not ([string]$rest[0]).StartsWith('-')) {
    $envName = [string]$rest[0]
    $rest = @($rest | Select-Object -Skip 1)
}

& (Join-Path $repoRoot 'common' 'load-env.ps1') -CallerDir $runDir -Name $envName

if (-not $env:BIN_DIR) { throw "BIN_DIR is not set in $envName" }
if (-not $env:BIN_NAME) { throw "BIN_NAME is not set in $envName" }

$exe = Join-Path $env:BIN_DIR $env:BIN_NAME 'llama-bench.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw "llama-bench.exe not found at $exe. Run .\install-llama-bin.ps1 first."
}

& $exe @rest
exit $LASTEXITCODE
