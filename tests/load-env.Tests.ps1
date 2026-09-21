#Requires -Version 7.0

BeforeAll {
    $script:LoadEnv = Join-Path $PSScriptRoot '..' 'common' 'load-env.ps1' | Resolve-Path -ErrorAction SilentlyContinue
    if (-not $script:LoadEnv) {
        $script:LoadEnv = Join-Path $PSScriptRoot '..' 'common' 'load-env.ps1'
    }

    # Every key a test may set, cleared before and after each test so one test
    # cannot make another pass.
    $script:Keys = @(
        'T_PLAIN', 'T_DQUOTED', 'T_SQUOTED', 'T_EQUALS', 'T_COMMENT', 'T_SPACED',
        'T_SPACES_IN_VALUE', 'T_WIN_PATH', 'T_EMPTY', 'T_HASH_IN_VALUE',
        'T_WHICH_FILE', 'T_INLINE', 'T_QUOTED_HASH', 'BIN_DIR', 'BIN_NAME',
        'LLAMA_ARG_HOST', 'LLAMA_ARG_PORT', 'LLAMA_ARG_N_GPU_LAYERS'
    )

    function Clear-TestKey {
        foreach ($k in $script:Keys) {
            [Environment]::SetEnvironmentVariable($k, $null, 'Process')
        }
    }

    function New-EnvDir {
        # A test helper writing to a fresh temporary directory does not need a
        # -WhatIf switch.
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([hashtable]$Files)
        $dir = Join-Path ([System.IO.Path]::GetTempPath()) ("load-env-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        foreach ($name in $Files.Keys) {
            Set-Content -LiteralPath (Join-Path $dir $name) -Value $Files[$name] -Encoding utf8NoBOM
        }
        return $dir
    }
}

Describe 'common/load-env.ps1' {

    BeforeEach { Clear-TestKey }
    AfterEach { Clear-TestKey }

    Context 'value parsing' {

        It 'sets a plain KEY=VALUE pair' {
            $dir = New-EnvDir @{ '.env' = 'T_PLAIN=hello' }
            & $script:LoadEnv -CallerDir $dir
            $env:T_PLAIN | Should -Be 'hello'
        }

        It 'removes surrounding double quotes' {
            $dir = New-EnvDir @{ '.env' = 'T_DQUOTED="0.0.0.0"' }
            & $script:LoadEnv -CallerDir $dir
            $env:T_DQUOTED | Should -Be '0.0.0.0'
        }

        It 'removes surrounding single quotes' {
            $dir = New-EnvDir @{ '.env' = "T_SQUOTED='on'" }
            & $script:LoadEnv -CallerDir $dir
            $env:T_SQUOTED | Should -Be 'on'
        }

        It 'keeps an equals sign inside the value' {
            $dir = New-EnvDir @{ '.env' = 'T_EQUALS=a=b=c' }
            & $script:LoadEnv -CallerDir $dir
            $env:T_EQUALS | Should -Be 'a=b=c'
        }

        It 'ignores a comment line and still reads the next key' {
            $dir = New-EnvDir @{ '.env' = @('# T_COMMENT=wrong', '   # indented comment', 'T_COMMENT=right') }
            & $script:LoadEnv -CallerDir $dir
            $env:T_COMMENT | Should -Be 'right'
        }

        It 'ignores blank lines' {
            $dir = New-EnvDir @{ '.env' = @('', '   ', 'T_PLAIN=value', '') }
            & $script:LoadEnv -CallerDir $dir
            $env:T_PLAIN | Should -Be 'value'
        }

        It 'trims whitespace around the key and the value' {
            $dir = New-EnvDir @{ '.env' = '  T_SPACED  =   spaced   ' }
            & $script:LoadEnv -CallerDir $dir
            $env:T_SPACED | Should -Be 'spaced'
        }

        It 'keeps spaces inside an unquoted value' {
            $dir = New-EnvDir @{ '.env' = 'T_SPACES_IN_VALUE=one two three' }
            & $script:LoadEnv -CallerDir $dir
            $env:T_SPACES_IN_VALUE | Should -Be 'one two three'
        }

        It 'keeps a Windows path whose directory name begins with a space' {
            # A leading space in a directory name is legal on NTFS and survives a
            # download, so a quoted value must keep it byte for byte.
            $p = 'C:\repo\models\ vendor_Model-GGUF\model-Q4_K_XL.gguf'
            $dir = New-EnvDir @{ '.env' = "T_WIN_PATH=`"$p`"" }
            & $script:LoadEnv -CallerDir $dir
            $env:T_WIN_PATH | Should -Be $p
        }

        It 'accepts an empty value' {
            $dir = New-EnvDir @{ '.env' = 'T_EMPTY=' }
            & $script:LoadEnv -CallerDir $dir
            $env:T_EMPTY | Should -Be ''
        }

        It 'keeps a hash character that is inside a value, not starting the line' {
            $dir = New-EnvDir @{ '.env' = 'T_HASH_IN_VALUE=abc#def' }
            & $script:LoadEnv -CallerDir $dir
            $env:T_HASH_IN_VALUE | Should -Be 'abc#def'
        }

        It 'strips an inline comment that follows whitespace, as bash source does' {
            $dir = New-EnvDir @{ '.env' = 'T_INLINE=8080 # the port' }
            & $script:LoadEnv -CallerDir $dir
            $env:T_INLINE | Should -Be '8080'
        }

        It 'keeps a hash character inside a quoted value' {
            $dir = New-EnvDir @{ '.env' = 'T_QUOTED_HASH="abc # def"' }
            & $script:LoadEnv -CallerDir $dir
            $env:T_QUOTED_HASH | Should -Be 'abc # def'
        }
    }

    Context 'file selection' {

        It 'defaults to .env when no name is given' {
            $dir = New-EnvDir @{ '.env' = 'T_WHICH_FILE=default'; '.env.bench' = 'T_WHICH_FILE=bench' }
            & $script:LoadEnv -CallerDir $dir
            $env:T_WHICH_FILE | Should -Be 'default'
        }

        It 'uses the name given in -Name' {
            $dir = New-EnvDir @{ '.env' = 'T_WHICH_FILE=default'; '.env.bench' = 'T_WHICH_FILE=bench' }
            & $script:LoadEnv -CallerDir $dir -Name '.env.bench'
            $env:T_WHICH_FILE | Should -Be 'bench'
        }
    }

    Context 'missing file' {

        It 'throws, so a calling script stops instead of running with no configuration' {
            $dir = New-EnvDir @{ '.env.bench' = 'T_WHICH_FILE=bench' }
            { & $script:LoadEnv -CallerDir $dir } | Should -Throw '*Missing*'
        }

        It 'exits with code 1 when run as its own process' {
            $dir = New-EnvDir @{ '.env.bench' = 'T_WHICH_FILE=bench' }
            & pwsh -NoProfile -File $script:LoadEnv -CallerDir $dir 2>$null
            $LASTEXITCODE | Should -Be 1
        }
    }

    Context 'the real example files in this repository' {

        It 'parses every key of llama/run/.env.server.example' {
            $example = Join-Path $PSScriptRoot '..' 'llama' 'run' '.env.server.example'
            $dir = New-EnvDir @{ '.env' = (Get-Content -LiteralPath $example) }
            & $script:LoadEnv -CallerDir $dir
            $env:BIN_DIR | Should -Be '/path/to/bin/dir'
            $env:LLAMA_ARG_HOST | Should -Be '0.0.0.0'
            $env:LLAMA_ARG_PORT | Should -Be '8080'
            $env:LLAMA_ARG_N_GPU_LAYERS | Should -Be '99'
        }
    }
}
