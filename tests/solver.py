"""Solves models with known solution:  python tests/solver.py --gid "E:/GiD/GiD 18.0" --out <folder>"""
import argparse
import math
import re
import subprocess
import sys
from pathlib import Path

from logic import run

SOLVER = Path(__file__).resolve().parent.parent / "ermesv2.gid/exec/win/ERMES_20.0.4.exe"


def solve(out, name):
    folder = out / name / f"{name}.gid"
    result = subprocess.run([str(SOLVER), name], cwd=folder, capture_output=True, text=True, timeout=200)
    (folder / f"{name}.info").write_text(result.stdout)
    return result.stdout, folder


def results(file):
    """{name: [values of each node]} of a results file in ascii"""
    found = {}
    for name, body in re.findall(r'Result\s+"?([^"\s]+)"?.*?\n\s*Values\s*\n(.*?)End Values', file.read_text(), re.S | re.I):
        found[name] = [[float(x) for x in line.split()[1:]] for line in body.splitlines() if line.strip()]
    return found


def check(name, value, expected, tolerance):
    good = abs(value - expected) <= tolerance
    print(f"{'OK  ' if good else 'FAIL'} {name}: {value:.5g} (expected {expected:.5g})")
    return good


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gid", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    out = args.out.resolve()
    log = run(args.gid, "solver.tcl", out)
    print(log)
    good = "FAIL" not in log and "END" in log

    info, _ = solve(out, "waveguide")
    values = {n: [float(x) for x in re.findall(r"[-+]?\d\.\d+e[-+]\d+", line)]
              for n, line in re.findall(r"\|(S\d\d)\| = (.*)", info)}
    if not values:
        print("FAIL waveguide without S-parameters\n", info[-1500:])
        return False
    good &= check("waveguide |S11|", values["S11"][1], 0, 0.05)
    good &= check("waveguide |S21|", values["S21"][1], 1, 0.02)

    info, folder = solve(out, "capacitor")
    fields = results(next(folder.glob("*.res")))
    print("results of the capacitor:", {n: len(v) for n, v in fields.items()})
    vectors = [v for n, v in fields.items() if n.startswith("E") and len(v[0]) >= 3][0]
    modules = [math.sqrt(sum(x * x for x in v[:3])) for v in vectors]
    good &= check("capacitor, minimum E (V/m)", min(modules), 5000, 50)
    good &= check("capacitor, maximum E (V/m)", max(modules), 5000, 50)
    return good


if __name__ == "__main__":
    sys.exit(not main())
