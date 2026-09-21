#Requires -Version 7.0
<#
.SYNOPSIS
    Downloads a prebuilt llama.cpp Windows CUDA release into BIN_DIR and points
    the .env files at it.

.DESCRIPTION
    Windows stands in for llama/build/build-llama-cuda.sh, which builds from
    source on Linux. Building on Windows needs Visual Studio Build Tools and the
    CUDA Toolkit, roughly 25 GB of tooling, for a binary the project already
    publishes.

    The directory it creates is named after the release archive, so it carries
    the build number and the CUDA version. install-cuda-runtime-libs.ps1 reads
    both back out of that name.

    Like build-llama-cuda.sh, this script finishes by writing BIN_NAME into every
    .env file in this directory that is not an .example file.

.PARAMETER Tag
    Release tag, for example b11065. Default: the newest tag matching ^b<digits>.

.PARAMETER Cuda
    CUDA version of the archive. Default 13.4.

    Do not lower this without checking the GPU. The 12.4 archive contains no
    sm_120 code, so it does not run on a Blackwell card (RTX 50 series).

.PARAMETER Arch
    x64 or arm64. Default x64.

.PARAMETER BinDir
    Where to extract. Default: BIN_DIR from the env file, or <repository>\bin
    when no env file exists yet.

.PARAMETER EnvFile
    Env file name in this directory, read for BIN_DIR. Default .env.

.PARAMETER Force
    Re-download and overwrite an existing directory.

.EXAMPLE
    .\install-llama-bin.ps1
    .\install-llama-bin.ps1 -Tag b11065 -Cuda 13.4
#>
[CmdletBinding()]
param(
    [string]$Tag,
    [string]$Cuda = '13.4',
    [ValidateSet('x64', 'arm64')]
    [string]$Arch = 'x64',
    [string]$BinDir,
    [string]$EnvFile = '.env',
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$runDir = $PSScriptRoot
$repoRoot = (Resolve-Path (Join-Path $runDir '..' '..')).Path
$loadEnv = Join-Path $repoRoot 'common' 'load-env.ps1'

# ---- resolve BIN_DIR ----
if (-not $BinDir) {
    if (Test-Path -LiteralPath (Join-Path $runDir $EnvFile)) {
        & $loadEnv -CallerDir $runDir -Name $EnvFile
        $BinDir = $env:BIN_DIR
    }
    if (-not $BinDir) {
        $BinDir = Join-Path $repoRoot 'bin'
        Write-Host "BIN_DIR not set, defaulting to $BinDir"
    }
}

# ---- resolve the release tag ----
if (-not $Tag) {
    Write-Host 'Querying the newest llama.cpp release'
    $releases = Invoke-RestMethod -Uri 'https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=20' `
        -Headers @{ 'User-Agent' = 'llm-ops' }
    $Tag = ($releases | Where-Object { $_.tag_name -match '^b\d+$' } | Select-Object -First 1).tag_name
    if (-not $Tag) {
        throw 'No release tag matching ^b<digits> found'
    }
}

$buildName = "llama-$Tag-bin-win-cuda-$Cuda-$Arch"
$asset = "$buildName.zip"
$url = "https://github.com/ggml-org/llama.cpp/releases/download/$Tag/$asset"
$outDir = Join-Path $BinDir $buildName

Write-Host "Tag:     $Tag"
Write-Host "Archive: $asset"
Write-Host "Target:  $outDir"

if ((Test-Path -LiteralPath (Join-Path $outDir 'llama-server.exe')) -and -not $Force) {
    Write-Host 'Already present. Use -Force to download it again.'
}
else {
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) $asset
    Write-Host "Downloading $url"
    Invoke-WebRequest -Uri $url -OutFile $tmp

    $size = (Get-Item -LiteralPath $tmp).Length
    $sha = (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash
    Write-Host ("Size:    {0} bytes ({1:N1} MiB)" -f $size, ($size / 1MB))
    Write-Host "SHA256:  $sha"

    if (Test-Path -LiteralPath $outDir) {
        Remove-Item -LiteralPath $outDir -Recurse -Force
    }
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null

    Write-Host 'Extracting'
    Expand-Archive -LiteralPath $tmp -DestinationPath $outDir -Force
    Remove-Item -LiteralPath $tmp -Force
}

$serverExe = Join-Path $outDir 'llama-server.exe'
if (-not (Test-Path -LiteralPath $serverExe)) {
    throw "llama-server.exe not found in $outDir after extraction"
}

# ---- update BIN_NAME in every .env file here, as build-llama-cuda.sh does ----
$envKey = 'BIN_NAME'
foreach ($file in (Get-ChildItem -LiteralPath $runDir -Filter '.env*' -File)) {
    if ($file.Name -like '*.example*') { continue }

    $lines = @(Get-Content -LiteralPath $file.FullName)
    if ($lines -match "^$envKey=") {
        $lines = $lines -replace "^$envKey=.*", "$envKey=$buildName"
    }
    else {
        $lines += "$envKey=$buildName"
    }
    Set-Content -LiteralPath $file.FullName -Value $lines -Encoding utf8NoBOM
    Write-Host "Updated $envKey=$buildName in $($file.Name)"
}

Write-Host ''
Write-Host "Done. Binaries at: $outDir"
Write-Host 'Next: .\install-cuda-runtime-libs.ps1'
