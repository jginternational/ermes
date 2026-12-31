"""Creates the models of the examples folder, solves them and checks the known solutions.

python tools/build_examples.py --gid "E:/GiD/GiD 18.0" --work <empty folder> [names]
The saved models look for ermesv2 in the problemtypes folder of GiD.
Only the examples that are right are copied to the examples folder.
"""
import argparse
import cmath
import math
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tests"))
from logic import make_portable, run  # noqa: E402
from solver import SOLVER, check  # noqa: E402

LIGHT = 299792458.0


def slab(permittivity, length, frequency, cutoff=0.0):
    """|S11| of a dielectric that fills a length of the line"""
    air, inside = (2 * math.pi / LIGHT * math.sqrt(e * frequency**2 - cutoff**2) for e in (1.0, permittivity))
    gamma = (air - inside) / (air + inside)
    phase = cmath.exp(-2j * inside * length)
    return abs(gamma * (1 - phase) / (1 - gamma**2 * phase))


def s_parameter(info, name):
    return float(re.findall(rf"\|{name}\| = \S+ dB \[ (\S+),", info)[0])


def lossless(info):
    return check("|S11|^2 + |S21|^2", s_parameter(info, "S11") ** 2 + s_parameter(info, "S21") ** 2, 1, 0.03)


CHECKS = {
    "Dielectric_Window": lambda i: check("|S11|", s_parameter(i, "S11"), slab(2.1, 6e-3, 10e9, LIGHT / 2 / 22.86e-3), 0.01)
    & lossless(i),
    "Coaxial_Bead": lambda i: check("|S11|", s_parameter(i, "S11"), slab(2.1, 10e-3, 4e9), 0.01) & lossless(i),
    "Waveguide_Bend": lossless,
    "Cavity_Sweep": lambda i: check("frequencies", len(re.findall(r"\|S21\|", i)), 21, 0),
    "Horn_Antenna": lambda i: check("|S11| is small", s_parameter(i, "S11"), 0, 0.2),
    # reference: mutual inductances of 300 rings of the disc and 240 of the coil, without the box
    "Induction_Heating": lambda i: check("heat (W)", float(re.findall(r"E\.J\*\s*\) = (\S+)", i)[0]) / 2, 0.750, 0.03),
    "Capacitor_Two_Layers": lambda i: check("finished", i.count("analysis finished"), 1, 0),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--gid", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("names", nargs="*", default=list(CHECKS))
    args = parser.parse_args()

    def build(name):
        return run(args.gid, "../tools/build_examples.tcl", args.work / name, EXAMPLE=name)

    with ThreadPoolExecutor(3) as pool:
        logs = list(pool.map(build, args.names))
    good = True
    for name, log in zip(args.names, logs):
        print(log.replace("END", "").strip(), flush=True)
        folder = args.work / name / f"{name}.gid"
        if f"written {name}" not in log:
            good = False
            continue
        with open(folder / f"{name}.info", "w") as output:
            subprocess.run([str(SOLVER), name], cwd=folder, stdout=output, timeout=1200)
        if CHECKS[name]((folder / f"{name}.info").read_text()):
            target = ROOT / "examples" / folder.name
            make_portable(folder)
            shutil.rmtree(target, ignore_errors=True)
            shutil.copytree(folder, target, ignore=shutil.ignore_patterns("*.lck", "Vector_Xo.bin"))
        else:
            good = False
    return good


if __name__ == "__main__":
    sys.exit(not main())
