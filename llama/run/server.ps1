#Requires -Version 7.0

# PowerShell counterpart of server.sh.
#
# Deliberately has no param() block. A param() block would claim every argument
# starting with a dash as a parameter of this script and corrupt the llama-server
# flags. The automatic $args array keeps them exactly as typed.
#
#   .\server.ps1                        loads .env
#   .\server.ps1 .env.other             loads .env.other
#   .\server.ps1 .env.other --top-k 40  loads .env.other, appends the flags
#   .\server.ps1 --top-k 40             loads .env, appends the flags
#
# Every other setting travels as a LLAMA_ARG_* environment variable read from the
# env file, which llama-server reads on its own. This script adds no flags.

$ErrorActionPreference = 'Stop'

$runDir = $PSScriptRoot
$repoRoot = (Resolve-Path (Join-Path $runDir '..' '..')).Path

$rest = @($args)
$envName = '.env'

# Same rule as the shell version: a first argument that does not start with a
# dash is the env file name, and is consumed.
if ($rest.Count -gt 0 -and -not ([string]$rest[0]).StartsWith('-')) {
    $envName = [string]$rest[0]
    $rest = @($rest | Select-Object -Skip 1)
}

& (Join-Path $repoRoot 'common' 'load-env.ps1') -CallerDir $runDir -Name $envName

if (-not $env:BIN_DIR) { throw "BIN_DIR is not set in $envName" }
if (-not $env:BIN_NAME) { throw "BIN_NAME is not set in $envName" }

$exe = Join-Path $env:BIN_DIR $env:BIN_NAME 'llama-server.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw "llama-server.exe not found at $exe. Run .\install-llama-bin.ps1 first."
}

& $exe @rest
exit $LASTEXITCODE
