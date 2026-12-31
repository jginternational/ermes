"""Repeats the production examples with ermesv2 and compares files and solutions.

python tests/examples.py --gid "E:/GiD/GiD 18.0" --ermes <folder with Examples and ERMES_20.0.6> --out <folder>
The examples are copied to the output folder: the originals are not modified.
"""
import argparse
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from compare import compare
from logic import make_portable, run
from solver import SOLVER


def solve(out, name, kind):
    """Solves in its own folder and returns the scalars of the output"""
    folder = out / kind
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir()
    for file in out.glob(f"{name}-{kind}*.dat"):
        shutil.copy(file, folder / file.name.replace(f"{name}-{kind}", name))
    result = subprocess.run([str(SOLVER), name], cwd=folder, capture_output=True, text=True, timeout=500)
    (folder / f"{name}.info").write_text(result.stdout)
    wanted = re.compile(r"^(\|S|Problem size|Iterations|.*(integral|power|energy|SAR|force|volume|heat).*[=:].*\d)", re.I)
    return [l.strip() for l in result.stdout.splitlines() if wanted.match(l.strip())], "analysis finished" in result.stdout


def example(args, name):
    out = args.out.resolve() / name
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    shutil.copytree(args.ermes / "Examples" / f"{name}.gid", out / f"{name}.gid")
    log = run(args.gid, "examples.tcl", out, EXAMPLE=name,
              ERMES_CLASSIC=(args.ermes.resolve() / "ERMES_20.0.6/ERMES.gid").as_posix())
    lines = [f"##### {name}", log.strip()]
    if "written new" not in log:
        return False, lines
    make_portable(out / "model" / f"{name}.gid")
    differences = compare(out / f"{name}-classic", out / f"{name}-new")
    lines += [f"{'FAIL' if differences else 'OK  '} files", *differences]
    if args.solve:
        solutions = [solve(out, name, kind) for kind in ("classic", "new")]
        lines += [f"  {kind}: {s[0]}, finished: {s[1]}" for kind, s in zip(("classic", "new"), solutions)]
    return not differences, lines


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gid", type=Path, required=True)
    parser.add_argument("--ermes", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--solve", action="store_true")
    args = parser.parse_args()
    names = ["Inductive_Filter", "Eddy_Currents", "Scattering"]
    with ThreadPoolExecutor(3) as pool:
        found = list(pool.map(lambda name: example(args, name), names))
    for _, lines in found:
        print("\n".join(lines))
    sys.exit(not all(good for good, _ in found))
