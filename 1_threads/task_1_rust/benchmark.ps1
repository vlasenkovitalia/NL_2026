$ErrorActionPreference = 'Stop'

# Benchmark settings
$threadCounts = @(1, 2, 4, 8, 14, 20)
$runs = 5
$inputFile = 'input_benchmark.txt'
$exe = '.\target\release\task_1_rust.exe'
$culture = [System.Globalization.CultureInfo]::InvariantCulture

function Invoke-BenchmarkRun {
    param([int]$Threads, [string]$OutputFile)

    $log = & $exe $inputFile $Threads $OutputFile
    if ($LASTEXITCODE -ne 0) {
        throw "Program failed with $Threads thread(s)."
    }

    $line = ($log | Where-Object { $_ -match '^Computation time:' }) -join ''
    if ($line -notmatch '^Computation time:\s*([0-9]+(?:\.[0-9]+)?)\s*ms\s*$') {
        throw "Cannot parse computation time: $line"
    }

    return [double]::Parse($Matches[1], $culture)
}

# Run relative to the project, even when called from another directory.
Push-Location $PSScriptRoot
try {
    if (-not (Test-Path -LiteralPath $inputFile -PathType Leaf)) {
        throw "Input file not found: $inputFile"
    }

    cargo build --release
    if ($LASTEXITCODE -ne 0) {
        throw 'Release build failed.'
    }

    New-Item -ItemType Directory -Path 'output' -Force | Out-Null

    $results = foreach ($t in $threadCounts) {
        $outputFile = "output/bench_$t.ppm"
        Write-Host "`nTesting $t thread(s)..."

        # One warm-up run, excluded from the statistics.
        Invoke-BenchmarkRun -Threads $t -OutputFile $outputFile | Out-Null

        # Measure computation time reported by the Rust program.
        $times = @(foreach ($i in 1..$runs) {
            $time = Invoke-BenchmarkRun -Threads $t -OutputFile $outputFile
            Write-Host ('  Run {0}: {1} ms' -f $i, $time.ToString('F3', $culture))
            $time
        })

        $sorted = @($times | Sort-Object)
        $median = $sorted[[int][math]::Floor($runs / 2)]
        if ($runs % 2 -eq 0) {
            $median = ($median + $sorted[($runs / 2) - 1]) / 2
        }
        if ($median -le 0) {
            throw 'Median is zero; use a larger benchmark input.'
        }

        [PSCustomObject]@{
            Threads = $t
            Min_ms = $sorted[0]
            Median_ms = $median
            Max_ms = $sorted[-1]
            Mean_ms = [math]::Round(($times | Measure-Object -Average).Average, 3)
        }
    }

    $baseline = $results[0].Median_ms
    $summary = @($results | Select-Object *,
        @{Name = 'Speedup'; Expression = {
            [math]::Round($baseline / $_.Median_ms, 3)
        }},
        @{Name = 'Efficiency_pct'; Expression = {
            [math]::Round(100 * $baseline / ($_.Median_ms * $_.Threads), 2)
        }})

    Write-Host "`nBenchmark results ($runs measured runs per configuration):"
    $summary | Format-Table -AutoSize
    $summary | Export-Csv -LiteralPath 'output/benchmark.csv' -NoTypeInformation

    # Compare the final image from each thread-count configuration.
    Write-Host 'SHA-256 verification:'
    $hashes = @(foreach ($t in $threadCounts) {
        Get-FileHash -LiteralPath "output/bench_$t.ppm" -Algorithm SHA256
    })
    $hashes | Select-Object Hash, @{Name = 'File'; Expression = {
        Split-Path -Leaf $_.Path
    }} | Format-Table -AutoSize

    if (@($hashes.Hash | Select-Object -Unique).Count -ne 1) {
        throw 'Images are different!'
    }
    Write-Host 'All images are identical.' -ForegroundColor Green
    Write-Host 'Results saved to output/benchmark.csv'
}
finally {
    Pop-Location
}
