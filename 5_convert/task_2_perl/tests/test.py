from pathlib import Path
import subprocess
import uuid
import shutil
import sys

# Keep the current working directory: resolving a Windows SUBST path
# can expose the original path containing non-ASCII characters.
if not Path("src/main.pl").is_file() or not Path("tests/games.pgn").is_file():
    raise SystemExit("Run python tests/test.py from the task_2_perl directory")
OUT = Path("output") / ("test-" + uuid.uuid4().hex)
OUT.mkdir(parents=True)

def run(command, source, target, ok=True):
    result = subprocess.run([*command, str(source), str(target)], capture_output=True, text=True, encoding="utf-8", errors="replace")
    if ok:
        assert result.returncode == 0 and target.is_file(), (result.stdout, result.stderr)
    else:
        assert result.returncode != 0 and "Error:" in result.stderr, (result.stdout, result.stderr)
        assert not target.exists(), f"Unexpected output: {target}"
    return result

import csv

cmd = [shutil.which("perl") or "perl", "src/main.pl"]
fields = ["Event", "Site", "Date", "Round", "White", "Black", "Result"]
def read_csv(path):
    with path.open(encoding="utf-8", newline="") as handle:
        reader = csv.reader(handle)
        assert next(reader) == fields
        return list(reader)

source = Path("tests/games.pgn")
target = OUT / "games.csv"
run(cmd, source, target)
actual = read_csv(target)
assert actual == [
    ["Friendly, round 1", "Moscow", "2026.12.01", "1", "Alice", "Bob", "0-1"],
    ["Training", "", "2026.12.02", "", "Carol", "Dan", "*"],
]
print("PASS: two games, order, comma and missing fields")
run(cmd, Path("tests/escaping.pgn"), OUT / "escaping.csv")
assert read_csv(OUT / "escaping.csv") == [[
    'Cup, "Final"', r"C:\Club", "2026.12.03", "3", "Иван", "Anna", "*"
]]
print("PASS: escaped quotes, backslash, UTF-8")
run(cmd, Path("tests/broken.pgn"), OUT / "broken.csv", False)
print("PASS: malformed tag rejected")
if "--known-only" in sys.argv:
    print("Known-value tests passed; independent PGN comparison NOT run")
else:
    import chess.pgn
    reference = []
    with source.open(encoding="utf-8") as handle:
        while (headers := chess.pgn.read_headers(handle)) is not None:
            reference.append([headers.get(key, "") for key in fields])
    assert actual == reference
    print("PASS: metadata matches python-chess")
    print("All Perl tests passed")
