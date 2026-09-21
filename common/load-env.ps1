#Requires -Version 7.0
<#
.SYNOPSIS
    Loads a KEY=VALUE environment file into the current process environment.

.DESCRIPTION
    PowerShell counterpart of common/load-env.sh.

    The shell version is sourced and resolves the caller's own directory through
    BASH_SOURCE[1]. PowerShell has no equivalent, so the caller passes its own
    directory in -CallerDir. Call this script with the call operator (&), not by
    dot-sourcing: variables are written to the process environment, which is not
    scoped, so the caller sees them either way.

    Unlike the shell version this is a parser, not an interpreter. Shell
    expansion ($OTHER), command substitution and line continuation are NOT
    supported. No file in this repository uses them.

.PARAMETER CallerDir
    Directory holding the environment file. Normally the caller's $PSScriptRoot.

.PARAMETER Name
    File name inside CallerDir. Defaults to .env.

.EXAMPLE
    & "$PSScriptRoot\..\..\common\load-env.ps1" -CallerDir $PSScriptRoot -Name '.env.bench'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$CallerDir,

    [string]$Name = '.env'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$envFile = Join-Path $CallerDir $Name

if (-not (Test-Path -LiteralPath $envFile -PathType Leaf)) {
    # Throwing rather than calling exit: a script started with & keeps running
    # after the script it called calls exit, which would leave the caller with
    # no configuration at all.
    throw "Missing $envFile"
}

foreach ($line in (Get-Content -LiteralPath $envFile)) {

    # Blank line, or a line whose first non-space character is #.
    if ($line -match '^\s*(#|$)') { continue }

    $separator = $line.IndexOf('=')
    if ($separator -lt 1) { continue }

    $key = $line.Substring(0, $separator).Trim()
    if ($key -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { continue }

    $value = $line.Substring($separator + 1).Trim()

    if ($value -match '^"([^"]*)"\s*(#.*)?$') {
        # Double quoted. Anything inside the quotes is kept verbatim.
        $value = $Matches[1]
    }
    elseif ($value -match "^'([^']*)'\s*(#.*)?$") {
        # Single quoted.
        $value = $Matches[1]
    }
    else {
        # Unquoted. A # that follows whitespace starts a comment, the same rule
        # bash applies; a # with no space before it is part of the value.
        $value = ($value -replace '\s+#.*$', '')
    }

    [Environment]::SetEnvironmentVariable($key, $value, 'Process')
}
