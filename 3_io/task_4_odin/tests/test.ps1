$ErrorActionPreference = 'Stop'
# Expected failures below are checked by exit code, not PowerShell error policy.
if (Test-Path variable:PSNativeCommandUseErrorActionPreference) {
    $PSNativeCommandUseErrorActionPreference = $false
}
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $exe = (Resolve-Path 'output/parity.exe').Path
    $work = Join-Path 'output' ('test-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $work | Out-Null
    function Run-Parity([string[]]$Arguments, [bool]$ExpectSuccess = $true) {
        & $exe @Arguments
        $success = $LASTEXITCODE -eq 0
        if ($success -ne $ExpectSuccess) {
            throw ('Unexpected exit code: ' + $LASTEXITCODE + ' for ' + ($Arguments -join ' '))
        }
    }
    function Assert-Bytes([string]$First, [string]$Second) {
        $a = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $First).Path)
        $b = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Second).Path)
        if ($a.Length -ne $b.Length) { throw 'Length mismatch' }
        for ($i = 0; $i -lt $a.Length; $i++) {
            if ($a[$i] -ne $b[$i]) { throw "Byte mismatch at $i" }
        }
    }
    $originals = @('tests/a.bin','tests/b.bin','tests/c.bin')
    $parity = Join-Path $work 'parity.bin'
    Run-Parity -Arguments (@('create',$parity) + $originals)
    Assert-Bytes $parity 'tests/expected_parity.bin'
    Write-Host 'PASS: parity across more than one block'
    for ($i = 0; $i -lt $originals.Count; $i++) {
        $rest = @()
        for ($j = 0; $j -lt $originals.Count; $j++) {
            if ($j -ne $i) { $rest += $originals[$j] }
        }
        $recovered = Join-Path $work "recovered_$i.bin"
        Run-Parity -Arguments (@('recover',$recovered,$parity) + $rest)
        Assert-Bytes $originals[$i] $recovered
        Write-Host "PASS: recovered $($originals[$i]) byte for byte"
    }
    $emptyParity = Join-Path $work 'empty_parity.bin'
    Run-Parity -Arguments @('create',$emptyParity,'tests/empty_a.bin','tests/empty_b.bin')
    Assert-Bytes $emptyParity 'tests/empty_a.bin'
    foreach ($missing in @('a','b')) {
        $remaining = if ($missing -eq 'a') { 'b' } else { 'a' }
        $emptyRecovered = Join-Path $work "empty_recovered_$missing.bin"
        Run-Parity -Arguments @('recover',$emptyRecovered,$emptyParity,"tests/empty_$remaining.bin")
        Assert-Bytes $emptyRecovered "tests/empty_$missing.bin"
    }
    Write-Host 'PASS: empty files and recovery'
    $bad = Join-Path $work 'bad.bin'
    Run-Parity -Arguments @('create',$bad,'tests/a.bin','tests/short.bin') -ExpectSuccess $false
    if (Test-Path $bad) { throw 'Output created for mismatched sizes' }
    Run-Parity -Arguments @('recover',$bad,$parity,'tests/short.bin') -ExpectSuccess $false
    if (Test-Path $bad) { throw 'Output created for mismatched sizes' }
    Write-Host 'PASS: incompatible sizes rejected'
    Run-Parity -Arguments (@('create',$parity) + $originals) -ExpectSuccess $false
    Assert-Bytes $parity 'tests/expected_parity.bin'
    Write-Host 'PASS: existing output protected'
    Write-Host 'All Odin tests passed'
} finally {
    Pop-Location
}
