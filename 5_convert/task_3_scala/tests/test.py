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
    result = subprocess.run([*command, str(source), str(target)], capture_output=True, text=True, encoding="utf-8", errors="replace")
    if ok:
        assert result.returncode == 0 and target.is_file(), (result.stdout, result.stderr)
    else:
        assert result.returncode != 0 and "Error:" in result.stderr, (result.stdout, result.stderr)
        assert not target.exists(), f"Unexpected output: {target}"
    return result

import numpy as np
from scipy.io import mmread, mminfo

Path("output/scala-workspace").mkdir(exist_ok=True)
cmd = [shutil.which("scala") or "scala", "run", "src/main.scala", "--server=false", "--workspace", "output/scala-workspace", "--"]
for name in ("matrix", "zero", "fraction"):
    source = Path(f"tests/{name}.csv")
    target = OUT / f"{name}.mtx"
    run(cmd, source, target)
    expected = np.loadtxt(source, delimiter=",", ndmin=2)
    actual = mmread(target)
    assert actual.shape == expected.shape
    np.testing.assert_array_equal(actual.toarray(), expected)
    assert mminfo(target) == (*expected.shape, int(np.count_nonzero(expected)), "coordinate", "real", "general")
    assert actual.nnz == np.count_nonzero(expected)
    assert not np.any(actual.data == 0)
    print("PASS: matches scipy.io.mmread:", name)
for name in ("ragged", "nonfinite", "overflow", "empty", "invalid", "missing"):
    run(cmd, Path(f"tests/{name}.csv"), OUT / f"{name}.mtx", False)
    print("PASS: rejected", name)
print("All Scala tests passed")
