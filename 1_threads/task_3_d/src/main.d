import std.algorithm : min;
import std.conv : to;
import std.datetime.stopwatch : StopWatch, AutoStart;
import std.exception : enforce;
import std.file : readText, mkdirRecurse;
import std.math : PI, sin, cos, hypot, abs, isFinite;
import std.parallelism : TaskPool;
import std.path : dirName;
import std.range : iota;
import std.stdio : File, stderr, writeln, writefln;
import std.string : split;

// Direct DFT: calculate one frequency coefficient and return its magnitude.
double amplitudeAt(const(double)[] signal, size_t k)
{
    double re = 0.0;
    double im = 0.0;
    const double factor = 2.0 * cast(double) PI / signal.length;
    foreach (n, sample; signal)
    {
        double angle = factor * k * n;
        re += sample * cos(angle);
        im -= sample * sin(angle);
    }
    double magnitude = hypot(re, im);
    enforce(isFinite(magnitude), "DFT result is not finite");
    return magnitude;
}

double[] spectrumSequential(const(double)[] signal)
{
    enforce(signal.length > 0, "Signal must not be empty");
    auto result = new double[signal.length];
    foreach (k; 0 .. signal.length)
        result[k] = amplitudeAt(signal, k);
    return result;
}

double[] spectrumParallel(const(double)[] signal, size_t threads)
{
    enforce(signal.length > 0, "Signal must not be empty");
    enforce(threads > 0, "Thread count must be positive");
    threads = min(threads, signal.length);
    if (threads == 1)
        return spectrumSequential(signal);

    auto result = new double[signal.length];
    // The calling thread also participates in parallel foreach.
    auto pool = new TaskPool(threads - 1);
    scope (exit) pool.finish(true);

    // Distribute contiguous frequency indices in work units.
    const size_t chunk = signal.length / threads / 4 + 1;
    foreach (k; pool.parallel(iota(signal.length), chunk))
        result[k] = amplitudeAt(signal, k);
    // The loop waits for all its work before returning.
    return result;
}

double[] parseSignal(string text)
{
    double[] signal;
    foreach (token; text.split())
    {
        auto value = to!double(token);
        enforce(isFinite(value), "Signal samples must be finite numbers");
        signal ~= value;
    }
    enforce(signal.length > 0, "Signal must not be empty");
    return signal;
}

void writeSpectrum(string path, const(double)[] spectrum)
{
    auto parent = dirName(path);
    if (parent.length && parent != ".")
        mkdirRecurse(parent);
    auto file = File(path, "w");
    file.writeln("k,amplitude");
    foreach (k, value; spectrum)
        file.writefln("%s,%.17g", k, value);
}

bool closeEnough(double actual, double expected)
{
    return isFinite(actual) && isFinite(expected) &&
        abs(actual - expected) <= 1e-9 * (1.0 + abs(expected));
}

void checkSpectrum(const(double)[] actual, const(double)[] expected)
{
    enforce(actual.length == expected.length, "Spectrum length mismatch");
    foreach (k, value; actual)
        enforce(closeEnough(value, expected[k]),
            "Spectrum mismatch at k=" ~ to!string(k));
}

void runTests()
{
    double[] constantSignal = [2, 2, 2, 2, 2, 2, 2, 2];
    double[] constantExpected = [16, 0, 0, 0, 0, 0, 0, 0];
    foreach (threads; [1, 2, 4])
        checkSpectrum(spectrumParallel(constantSignal, threads), constantExpected);
    writeln("PASS: constant signal");

    double[] impulse = [1, 0, 0, 0, 0, 0, 0, 0];
    double[] impulseExpected = [1, 1, 1, 1, 1, 1, 1, 1];
    foreach (threads; [1, 2, 4])
        checkSpectrum(spectrumParallel(impulse, threads), impulseExpected);
    writeln("PASS: unit impulse");

    double[] sineSignal = [0, 1, 0, -1, 0, 1, 0, -1];
    double[] sineExpected = [0, 0, 4, 0, 0, 0, 4, 0];
    foreach (threads; [1, 2, 4])
        checkSpectrum(spectrumParallel(sineSignal, threads), sineExpected);
    writeln("PASS: sine wave (k=2 and k=6)");

    double[] mixed = [0.25, -2.0, 3.5, 0.0, 1.0, -0.75, 4.0, 2.0, -1.0];
    auto reference = spectrumSequential(mixed);
    foreach (threads; [1, 2, 4, 8, 20])
        checkSpectrum(spectrumParallel(mixed, threads), reference);
    writeln("PASS: sequential and parallel results");

    double[] single = [-3.5];
    double[] singleExpected = [3.5];
    checkSpectrum(spectrumParallel(single, 4), singleExpected);
    writeln("PASS: single sample");

    foreach (invalid; ["", "1 abc", "nan", "inf"])
    {
        bool rejected = false;
        try { parseSignal(invalid); }
        catch (Exception e) { rejected = true; }
        enforce(rejected, "Invalid signal accepted");
    }
    bool rejected = false;
    try { spectrumParallel(single, 0); }
    catch (Exception e) { rejected = true; }
    enforce(rejected, "Zero threads accepted");
    writeln("PASS: invalid input");
    writeln("Tests passed: 6/6");
}

int main(string[] args)
{
    try
    {
        if (args.length == 2 && args[1] == "--test")
        {
            runTests();
            return 0;
        }
        enforce(args.length == 4,
            "Usage: spectrum <input.txt> <threads> <output.csv> or spectrum --test");
        auto threads = to!size_t(args[2]);
        enforce(threads > 0, "Thread count must be positive");
        auto signal = parseSignal(readText(args[1]));

        auto timer = StopWatch(AutoStart.yes);
        auto spectrum = spectrumParallel(signal, threads);
        timer.stop();
        double elapsed = timer.peek.total!"nsecs" / 1_000_000.0;

        writeSpectrum(args[3], spectrum);
        writefln("Samples: %s", signal.length);
        writefln("Threads requested: %s", threads);
        writefln("Threads used: %s", min(threads, signal.length));
        writefln("Computation time: %.3f ms", elapsed);
        writefln("Output: %s", args[3]);
        return 0;
    }
    catch (Exception e)
    {
        stderr.writeln("Error: ", e.msg);
        return 1;
    }
}
