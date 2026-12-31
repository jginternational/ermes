"""Solves models with known solution with the options of ERMES 20.0.6: direct solver, power balance, reuse of a
solution, B vector, matched Gaussian beam and charge of the current sources:
python tests/options.py --gid "E:/GiD/GiD 18.0" --out <folder>"""
import argparse
import math
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from logic import run
from solver import SOLVER, check

MODELS = ["guide", "beam", "charge"]


def solve(folder):
    result = subprocess.run([str(SOLVER), "model"], cwd=folder, capture_output=True, text=True, timeout=200)
    (folder / "model.info").write_text(result.stdout)
    if result.returncode:
        print(f"FAIL {folder.name}: exit status {result.returncode}\n", result.stdout[-1000:])
    return result.returncode == 0


def rows(text):
    return {int(line.split()[0]): [float(x) for x in line.split()[1:]] for line in text.splitlines() if line.strip()}


def fields(folder):
    """{name: {node: values}} of the results in ascii"""
    text = next(folder.glob("*.res")).read_text()
    return {name: rows(body) for name, body in
            re.findall(r'Result\s+"?([^"\s]+)"?.*?\n\s*Values\s*\n(.*?)End Values', text, re.S | re.I)}


def coordinates(folder):
    text = next(folder.glob("*.msh")).read_text()
    nodes = {}
    for body in re.findall(r"Coordinates\s*\n(.*?)End Coord", text, re.S | re.I):
        nodes.update(rows(body))
    return nodes


def difference(a, b):
    """largest difference between two results, relative to the maximum of each field"""
    worst = 0
    for name, values in a.items():
        largest = max(abs(x) for v in values.values() for x in v) or 1
        worst = max(worst, max(abs(x - y) for n, v in values.items() for x, y in zip(v, b[name][n])) / largest)
    return worst


def check_guide(out):
    if not all([solve(out / name) for name in ("iterative", "direct", "only_b", "matrix")]):
        return False
    shutil.copy(out / "iterative/Vector_Xo.bin", out / "reuse")
    if not solve(out / "reuse"):
        return False
    reference = fields(out / "iterative")
    good = check("direct solver, difference with the iterative one", difference(reference, fields(out / "direct")), 0, 1e-4)
    good &= check("reused solution, difference", difference(reference, fields(out / "reuse")), 0, 1e-12)
    same = (out / "only_b/Vector_B_new.bin").read_bytes() == (out / "matrix/Vector_B.bin").read_bytes()
    good &= check("B vector, same file as in a normal run", same, 1, 0)
    line = (out / "direct/Integrals/Power_Balance.dat").read_text().split("\n")[-2]
    _, p_in, p_out, p_abs = [float(x) for x in line.split()]
    good &= check("power balance, (out + absorbed) / in", (p_out + p_abs) / p_in, 1, 1e-6)
    info = (out / "direct/model.info").read_text()
    s11, s21 = [float(x) for x in re.findall(r"\|S\d\d\| = \S+ dB \[ (\S+),", info)]
    good &= check("power balance, absorbed / in from the S-parameters", p_abs / p_in, 1 - s21**2 / (1 - s11**2), 0.01)
    # attenuation of the TE10 mode
    w = 2 * math.pi * 1e10
    gamma = ((math.pi / 0.02)**2 - (w / 299792458)**2 + 1j * w * 4e-7 * math.pi * 0.05)**0.5
    good &= check("waveguide with losses |S21|", s21, math.exp(-gamma.real * 0.05), 0.02)
    return good


def check_beam(out):
    good = True
    for element_type in ("EDG_2nd", "RME_2nd"):
        errors = {}
        for match in ("Matched", "Standard"):
            folder = out / f"beam_{element_type}_{match}"
            if not solve(folder):
                return False
            nodes, field = coordinates(folder), fields(folder)
            # standing wave of 2 V/m
            squares = [(math.hypot(field["rE"][n][1], field["iE"][n][1])
                        - 2 * abs(math.sin(2 * math.pi * (nodes[n][2] - 2))))**2 for n in field["rE"]]
            errors[match] = math.sqrt(sum(squares) / len(squares))
        good &= check(f"tilted beam {element_type}, error of E (V/m)", errors["Matched"], 0, 0.02)
        # the reflection at the port, without the option
        good &= check(f"tilted beam {element_type}, error with Standard", errors["Standard"], 0.11, 0.05)
    return good


def check_charge(out):
    good = True
    for name, source, rest in (("E", -1, 0), ("EDG_1st_On", -1, 0), ("RME_1st_On", -1, 0),
                               # without the charge ERMES gives the average
                               ("RME_1st_Off", -0.5, -0.5)):
        folder = out / f"charge_{name}"
        if not solve(folder):
            return False
        nodes, field = coordinates(folder), fields(folder)["rE"]
        for where, low, high, expected in (("source", 0.1, 0.4, source), ("rest", 0.6, 0.9, rest)):
            values = [v[2] for n, v in field.items() if low < nodes[n][2] < high]
            worst = max(values, key=lambda v: abs(v - expected))
            good &= check(f"charge {name}, Ez in the {where} (V/m)", worst, expected, 1e-3)
    return good


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gid", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    out = args.out.resolve()
    with ThreadPoolExecutor() as pool:
        logs = list(pool.map(lambda m: run(args.gid, "options.tcl", out / m, MODEL=m), MODELS))
    good = True
    # one after another: the solver uses all the cores
    for model, log, check_model in zip(MODELS, logs, (check_guide, check_beam, check_charge)):
        if "FAIL" in log or "END" not in log:
            print(f"FAIL {model}\n{log}")
            good = False
        else:
            good &= check_model(out / model)
    return good


if __name__ == "__main__":
    sys.exit(not main())
