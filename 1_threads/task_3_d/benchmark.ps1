$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    New-Item -ItemType Directory -Force output | Out-Null
    & dmd -O -release -inline -of=output/spectrum.exe -od=output src/main.d
    if ($LASTEXITCODE -ne 0) { throw 'Compilation failed' }

    $threads = @(1, 2, 4, 8, 14, 20)
    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    $exe = '.\output\spectrum.exe'
    $results = foreach ($t in $threads) {
        Write-Host "`nTesting $t thread(s)..."
        $path = "output/bench_$t.csv"
        & $exe input_benchmark.txt $t $path | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Warm-up failed' }
        $times = foreach ($i in 1..5) {
            $log = & $exe input_benchmark.txt $t $path
            if ($LASTEXITCODE -ne 0) { throw 'Run failed' }
            $line = $log | Where-Object { $_ -match '^Computation time:' }
            if ($line -notmatch '^Computation time:\s*([0-9.]+)\s*ms$') {
                throw 'Cannot parse computation time'
            }
            $time = [double]::Parse($Matches[1], $culture)
            Write-Host "  Run ${i}: $time ms"
            $time
        }
        $sorted = @($times | Sort-Object)
        [PSCustomObject]@{ Threads = $t; Median_ms = $sorted[2] }
    }
    $base = $results[0].Median_ms
    $summary = $results | Select-Object Threads, Median_ms,
        @{Name='Speedup'; Expression={ [math]::Round($base / $_.Median_ms, 3) }}
    $summary | Format-Table -AutoSize
    $summary | Export-Csv output/benchmark.csv -NoTypeInformation

    # Compare numerical values rather than formatted bytes.
    $reference = @(Import-Csv output/bench_1.csv)
    foreach ($t in $threads) {
        $actual = @(Import-Csv "output/bench_$t.csv")
        if ($actual.Count -ne $reference.Count) { throw 'Spectrum length mismatch' }
        for ($i = 0; $i -lt $reference.Count; $i++) {
            $a = [double]::Parse($actual[$i].amplitude, $culture)
            $b = [double]::Parse($reference[$i].amplitude, $culture)
            if ($actual[$i].k -ne $reference[$i].k -or
                [double]::IsNaN($a) -or [double]::IsInfinity($a) -or
                [double]::IsNaN($b) -or [double]::IsInfinity($b) -or
                [math]::Abs($a - $b) -gt 1e-9 * (1 + [math]::Abs($b))) {
                throw "Spectrum mismatch: threads=$t, k=$i"
            }
        }
    }
    Write-Host 'All spectra match within tolerance.'
    Write-Host 'Results saved to output/benchmark.csv'
}
finally {
    Pop-Location
}
