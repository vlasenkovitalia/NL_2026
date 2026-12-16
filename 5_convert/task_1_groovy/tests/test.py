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

import ast
import nbformat
from nbconvert.exporters import PythonExporter

cmd = [shutil.which("groovy") or "groovy", "src/main.groovy"]
source = Path("tests/sample.ipynb")
target = OUT / "sample.py"
run(cmd, source, target)
actual = target.read_text(encoding="utf-8")
assert actual == Path("tests/expected.txt").read_text(encoding="utf-8")
print("PASS: code order, exact source, skipped cells and outputs")
notebook = nbformat.read(source, as_version=4)
reference, _ = PythonExporter().from_notebook_node(notebook)
assert ast.dump(ast.parse(actual)) == ast.dump(ast.parse(reference))
print("PASS: Python syntax tree matches nbconvert export")
run(cmd, Path("tests/no_code.ipynb"), OUT / "empty.py")
assert (OUT / "empty.py").stat().st_size == 0
print("PASS: no code cells")
for name in ("wrong_version", "non_python", "invalid_source"):
    run(cmd, Path(f"tests/{name}.ipynb"), OUT / f"{name}.py", False)
    print("PASS: rejected", name)
print("All Groovy tests passed")
