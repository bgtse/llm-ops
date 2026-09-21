#Requires -Version 7.0
<#
.SYNOPSIS
    Installs the CUDA runtime libraries the prebuilt llama.cpp binaries need.

.DESCRIPTION
    PowerShell counterpart of install-cuda-runtime-libs.sh.

    The Linux version adds the NVIDIA apt repository and installs
    cuda-runtime-X-Y. Windows has no apt, so the equivalent is the cudart
    archive the llama.cpp project publishes on the same release:

        cudart-llama-bin-win-cuda-<version>-<arch>.zip

    The Linux version reads the CUDA major version out of the binary with ldd.
    Windows has no ldd, and dumpbin comes with Visual Studio, which is not
    required here. BIN_NAME already carries the release tag and the CUDA
    version, so it is read from there instead.

.PARAMETER EnvFile
    Env file name in this directory. Default .env.

.PARAMETER Force
    Download and extract again even when the DLLs are already present.

.EXAMPLE
    .\install-cuda-runtime-libs.ps1
    .\install-cuda-runtime-libs.ps1 -EnvFile .env.bench -Force
#>
[CmdletBinding()]
param(
    [string]$EnvFile = '.env',
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$runDir = $PSScriptRoot
$repoRoot = (Resolve-Path (Join-Path $runDir '..' '..')).Path

Write-Host '[1/5] Load environment'
& (Join-Path $repoRoot 'common' 'load-env.ps1') -CallerDir $runDir -Name $EnvFile

if (-not $env:BIN_DIR) { throw "BIN_DIR is not set in $EnvFile" }
if (-not $env:BIN_NAME) { throw "BIN_NAME is not set in $EnvFile" }

$binPath = Join-Path $env:BIN_DIR $env:BIN_NAME
if (-not (Test-Path -LiteralPath $binPath -PathType Container)) {
    throw "$binPath does not exist. Run .\install-llama-bin.ps1 first."
}

Write-Host '[2/5] Read the CUDA version out of BIN_NAME'
if ($env:BIN_NAME -notmatch '^llama-(b\d+)-bin-win-cuda-([\d.]+)-(x64|arm64)$') {
    throw @"
Cannot read the CUDA version from BIN_NAME='$($env:BIN_NAME)'.
Expected the release archive name, for example:
  llama-b11065-bin-win-cuda-13.4-x64
"@
}
$tag = $Matches[1]
$cuda = $Matches[2]
$arch = $Matches[3]
Write-Host "Release tag: $tag, CUDA: $cuda, architecture: $arch"

Write-Host '[3/5] Check what is already present'
$existing = @(Get-ChildItem -LiteralPath $binPath -Filter 'cudart64_*.dll' -File -ErrorAction SilentlyContinue)
if ($existing.Count -gt 0 -and -not $Force) {
    Write-Host 'CUDA runtime already present:'
    $existing | ForEach-Object { Write-Host "  $($_.Name)" }
    Write-Host 'Nothing to do. Use -Force to install it again.'
    return
}

Write-Host '[4/5] Download the cudart archive'
# The cudart archive is not versioned by build: one archive serves every build
# of the same CUDA version, so its name carries no release tag.
$asset = "cudart-llama-bin-win-cuda-$cuda-$arch.zip"
$url = "https://github.com/ggml-org/llama.cpp/releases/download/$tag/$asset"
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) $asset

Write-Host "  $url"
Invoke-WebRequest -Uri $url -OutFile $tmp

$size = (Get-Item -LiteralPath $tmp).Length
Write-Host ("  Size:   {0} bytes ({1:N1} MiB)" -f $size, ($size / 1MB))
Write-Host "  SHA256: $((Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash)"

Write-Host "[5/5] Extract into $binPath"
Expand-Archive -LiteralPath $tmp -DestinationPath $binPath -Force
Remove-Item -LiteralPath $tmp -Force

$required = 'cudart64_*.dll', 'cublas64_*.dll', 'cublasLt64_*.dll'
$missing = @()
foreach ($pattern in $required) {
    $found = @(Get-ChildItem -LiteralPath $binPath -Filter $pattern -File -ErrorAction SilentlyContinue)
    if ($found.Count -eq 0) {
        $missing += $pattern
    }
    else {
        $found | ForEach-Object { Write-Host ("  {0,-24} {1,12:N0} bytes" -f $_.Name, $_.Length) }
    }
}

if ($missing.Count -gt 0) {
    throw "Missing after extraction: $($missing -join ', ')"
}

Write-Host ''
Write-Host 'Done. CUDA runtime installed.'
