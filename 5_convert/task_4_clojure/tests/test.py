from pathlib import Path
import subprocess
import uuid
import os
import shutil
import sys

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
OUT = Path("output") / ("test-" + uuid.uuid4().hex)
OUT.mkdir(parents=True)

def run(command, source, target, ok=True):
    result = subprocess.run([*command, source.as_posix(), target.as_posix()], capture_output=True, text=True, encoding="utf-8", errors="replace")
    if ok:
        assert result.returncode == 0 and target.is_file(), (result.stdout, result.stderr)
    else:
        assert result.returncode != 0 and "Error:" in result.stderr, (result.stdout, result.stderr)
        assert not target.exists(), f"Unexpected output: {target}"
    return result

import csv
import xml.etree.ElementTree as ET

cmd = (["wsl", "clojure"] if os.name == "nt" else ["clojure"]) + ["src/main.clj"]
ns = {"g": "http://www.topografix.com/GPX/1/1"}
for name, count in (("track", 4), ("prefixed", 1), ("empty", 0)):
    source = Path(f"tests/{name}.gpx")
    target = OUT / f"{name}.csv"
    run(cmd, source, target)
    root = ET.parse(source).getroot()
    expected = [[p.attrib["lat"], p.attrib["lon"], p.findtext("g:ele", "", ns), p.findtext("g:time", "", ns)] for p in root.findall("g:trk/g:trkseg/g:trkpt", ns)]
    with target.open(encoding="utf-8", newline="") as handle:
        reader = csv.reader(handle)
        assert next(reader) == ["latitude", "longitude", "elevation", "time"]
        actual = list(reader)
    assert actual == expected and len(actual) == count
    print("PASS: track points match XML:", name)
for name in ("broken", "invalid"):
    run(cmd, Path(f"tests/{name}.gpx"), OUT / f"{name}.csv", False)
    print("PASS: rejected", name)
print("All Clojure tests passed")
