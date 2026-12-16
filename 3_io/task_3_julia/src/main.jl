using Printf
using Test

# Read little-endian fields explicitly, independently of host byte order.
u16(io) = Int(ltoh(read(io, UInt16)))
u32(io) = Int(ltoh(read(io, UInt32)))
fourcc(io) = String(read(io, 4))

function analyze(path, threshold)
    0 <= threshold <= 1 || error("Threshold must be between 0 and 1")
    open(path, "r") do io
        total = filesize(path)
        fourcc(io) == "RIFF" || error("Expected RIFF")
        riff_end = 8 + u32(io)
        riff_end == total && riff_end >= 12 || error("Invalid RIFF size")
        fourcc(io) == "WAVE" || error("Expected WAVE")
        rate = 0
        data_pos = -1
        data_size = 0
        fmt_seen = false
        # Locate chunks; skip unknown ones, including their alignment byte.
        while position(io) < riff_end
            riff_end - position(io) >= 8 || error("Truncated chunk header")
            id = fourcc(io)
            n = u32(io)
            start = position(io)
            padded_end = start + n + (isodd(n) ? 1 : 0)
            padded_end <= riff_end || error("Truncated chunk: $id")
            if id == "fmt "
                !fmt_seen && n >= 16 || error("Invalid or repeated fmt chunk")
                fmt_seen = true
                format = u16(io); channels = u16(io); rate = u32(io)
                byte_rate = u32(io); align = u16(io); bits = u16(io)
                format == 1 && channels == 1 && bits == 16 || error("Only mono PCM16 is supported")
                rate > 0 && align == 2 && byte_rate == 2*rate || error("Invalid PCM format fields")
            elseif id == "data"
                data_pos == -1 && iseven(n) || error("Invalid or repeated data chunk")
                data_pos, data_size = start, n
            end
            seek(io, padded_end)
        end
        fmt_seen && data_pos >= 0 || error("Missing fmt or data chunk")
        seek(io, data_pos)
        samples = data_size ÷ 2
        peak = 0.0; sumsq = 0.0
        silence = Tuple{Float64,Float64}[]
        silence_start = -1
        # Read signed samples, normalize to [-1, 1), track contiguous quiet runs.
        for i in 0:(samples-1)
            amplitude = abs(Float64(ltoh(read(io, Int16))) / 32768.0)
            peak = max(peak, amplitude)
            sumsq += amplitude^2
            if amplitude <= threshold
                if silence_start == -1
                    silence_start = i
                end
            elseif silence_start != -1
                push!(silence, (silence_start/rate, i/rate))
                silence_start = -1
            end
        end
        if silence_start != -1
            push!(silence, (silence_start/rate, samples/rate))
        end
        rms = samples == 0 ? 0.0 : sqrt(sumsq/samples)
        return (; rate, samples, duration=samples/rate, peak, rms, threshold, silence)
    end
end

function render(result)
    io = IOBuffer()
    @printf(io, "Sample rate: %d Hz\nSamples: %d\nDuration: %.9f s\n", result.rate, result.samples, result.duration)
    @printf(io, "Peak amplitude: %.9f\nRMS amplitude: %.9f\nSilence threshold: %.9f\n", result.peak, result.rms, result.threshold)
    println(io, "Silence intervals (seconds, end exclusive): ", length(result.silence))
    for (a,b) in result.silence
        @printf(io, "[%.9f, %.9f)\n", a,b)
    end
    return String(take!(io))
end

function tests()
    @testset "WAV analysis" begin
        r = analyze("tests/known.wav", 0.0)
        @test r.rate == 8000
        @test r.samples == 8000
        @test r.duration == 1.0
        @test r.peak == 1.0
        @test r.rms ≈ sqrt(0.3125)
        @test r.silence == [(0.0,0.25),(0.5,0.75)]
        @test analyze("tests/known.wav", 0.5).silence == [(0.0,0.75)]
        @test analyze("tests/known.wav", 1.0).silence == [(0.0,1.0)]
        @test analyze("tests/with_junk.wav", 0.0) == r
        e = analyze("tests/empty.wav", 0.0)
        @test e.samples == 0 && e.duration == 0 && e.peak == 0 && e.rms == 0 && isempty(e.silence)
        @test_throws ErrorException analyze("tests/stereo.wav", 0.0)
        @test_throws ErrorException analyze("tests/broken.wav", 0.0)
        @test_throws ErrorException analyze("tests/known.wav", -0.1)
        @test_throws ErrorException analyze("tests/known.wav", NaN)
    end
end

function main()
    if ARGS == ["--test"]
        tests(); return
    end
    length(ARGS) == 3 || error("Usage: julia src/main.jl input.wav report.txt threshold | --test")
    input, output, raw = ARGS
    threshold = tryparse(Float64, raw)
    threshold !== nothing || error("Invalid threshold")
    ispath(output) && error("Report already exists; choose a new name")
    result = analyze(input, threshold)
    text = render(result)
    open(output, "w") do io
        write(io, text)
    end
    print(text)
end

try
    main()
catch err
    println(stderr, "Error: ", sprint(showerror, err))
    exit(1)
end
