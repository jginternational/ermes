"""Checks that ermesv2 writes the same input files as the classic problemtype.

python tests/compare.py --gid "E:/GiD/GiD 18.0" --classic <path>/ERMES.gid --out <folder>

The order of the elements and the numbers of PROPERTIES[n] can change: the numbers are
replaced by the content of the property before comparing.
"""
import argparse
import os
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent
NUMBER = re.compile(r"(?<![\w.])-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?(?![\w.])")


def canonical(line):
    """Numbers with 9 significant digits, without spaces around symbols"""
    if line.startswith("for(TIME"):
        # the classic files have few digits, so the rounding can add one step to the 32 ones
        step, end = re.match(r"for\(TIME = *(\S+); *TIME < *([^;]+);", line).groups()
        step, end = float(step), sum(float(x) for x in end.split("+"))
        return f"TIME {step:.2g} 32 steps: {31.9 < end / step < 33.1}"
    line = NUMBER.sub(lambda m: "%.9g" % (float(m[0]) + 0.0), line.strip())
    return re.sub(r"\s*([=(),;<+\[\]])\s*", r"\1", line)


def read(path):
    text = path.read_text(encoding="utf8", errors="replace")
    lines = [canonical(l) for l in text.splitlines() if not l.strip().startswith("//")]
    return [l for l in lines if l]


def properties(lines):
    result = {}
    for line in lines:
        m = re.match(r"PROPERTIES\[(\d+)\]\.(\w+)=(.*);", line)
        result.setdefault(m[1], []).append(f"{m[2]}={m[3]}")
    return {k: "{" + " ".join(sorted(v)) + "}" for k, v in result.items()}


def resolve(line, props):
    """Replaces the ids of the properties, that are the last arguments"""
    m = re.match(r"(\w+)\((.*)\);$", line)
    count = {"VE": 1, "JE": 1, "GRC": 1, "PFF": 1, "RWP": 1, "COP": 1, "PBC": 2,
             "PRWP": 1, "PCOP": 1, "PSIE": 1, "PVIE": 1}.get(m[1], 0) if m else 0
    if not count:
        return line
    args = m[2].split(",")
    nodes, ids = args[:-count], args[-count:]
    # the order of the nodes only matters because of the orientation
    return f"{m[1]}({','.join(nodes)}|{','.join(props.get(i, i) for i in ids)})"


def sort_prints(lines):
    """Real and imaginary part of J are written in other order in the classic files"""
    return "\n".join(lines).replace("Print(REAL_J);\nPrint(IMAG_J);", "Print(IMAG_J);\nPrint(REAL_J);").split("\n")


def compare(classic, new):
    """List of differences between two sets of files"""
    differences = []
    props = [properties(read(Path(f"{base}-11.dat"))) for base in (classic, new)]
    for suffix in [""] + [f"-{i}" for i in range(1, 20)]:
        if suffix == "-11":
            continue  # compared through the elements that use each property
        a, b = ([resolve(l, p) for l in read(Path(f"{base}{suffix}.dat"))]
                for base, p in zip((classic, new), props))
        if suffix == "-12" and a and b:
            a[0], b[0] = props[0][a[0]], props[1][b[0]]
            a, b = " ".join(a).split(), " ".join(b).split()
        elif suffix not in ("", "-14", "-18"):
            a, b = sorted(a), sorted(b)
        elif suffix == "-18":
            a, b = sort_prints(a), sort_prints(b)
        if a != b:
            missing, extra = list((Counter(a) - Counter(b)).elements()), list((Counter(b) - Counter(a)).elements())
            text = "".join(f"\n      {sign} {l}" for sign, ls in (("-", missing), ("+", extra)) for l in ls[:4])
            differences.append(f"    {suffix or '.dat'}: {len(missing)} missing, {len(extra)} extra{text}")
    return differences


def run_gid(args):
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("*.dat"):
        old.unlink()
    batch = out / "run.bch"
    batch.write_text(f"*****TCL source {{{(HERE / 'cases.tcl').as_posix()}}}\n")
    env = dict(os.environ, ERMES_TEST_OUT=out.as_posix(), ERMES_CLASSIC=args.classic.resolve().as_posix(),
               ERMES_NEW=(HERE.parent / "ermesv2.gid").as_posix(),
               TCL_LIBRARY=(args.gid / "scripts/tcl").as_posix(), TK_LIBRARY=(args.gid / "scripts/tk").as_posix())
    subprocess.run([str(args.gid / "gid_Mesa/gid_offscreen.exe"), "-b", str(batch), "-n"], cwd=args.gid, env=env,
                   timeout=300)
    return (out / "log.txt").read_text(encoding="utf8", errors="replace")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gid", type=Path, required=True)
    parser.add_argument("--classic", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--only-compare", action="store_true")
    args = parser.parse_args()
    log = (args.out / "log.txt").read_text(errors="replace") if args.only_compare else run_gid(args)
    problems = [l for l in log.splitlines() if not l.startswith(("written ", "END"))]
    print("\n".join(problems))
    failed = bool(problems) or "END" not in log
    names = re.findall(r"^Run (\w+)", (HERE / "cases.tcl").read_text(), re.M)
    for name in names:
        if f"written {name} classic" not in log or f"written {name} new" not in log:
            print(f"FAIL {name}: not written")
            failed = True
            continue
        differences = compare(args.out / f"{name}-classic", args.out / f"{name}-new")
        failed |= bool(differences)
        print(f"{'FAIL' if differences else 'OK  '} {name}", *differences, sep="\n")
    sys.exit(failed)


if __name__ == "__main__":
    main()
