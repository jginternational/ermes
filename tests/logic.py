"""Runs logic.tcl in GiD:  python tests/logic.py --gid "E:/GiD/GiD 18.0" --out <folder>"""
import argparse
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent


def run(gid, script, out, **variables):
    """Runs a Tcl script in GiD without windows, and returns its log"""
    out = out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    batch = out / "run.bch"
    batch.write_text(f"*****TCL source {{{(HERE / script).as_posix()}}}\n")
    env = dict(os.environ, ERMES_TEST_OUT=out.as_posix(), ERMES_NEW=variables.pop("ERMES_NEW", (HERE.parent / "ermesv2.gid").as_posix()),
               TCL_LIBRARY=(gid / "scripts/tcl").as_posix(), TK_LIBRARY=(gid / "scripts/tk").as_posix(), **variables)
    subprocess.run([str(gid / "gid_Mesa/gid_offscreen.exe"), "-b", str(batch), "-n"], cwd=gid, env=env, timeout=300)
    return (out / "log.txt").read_text(encoding="utf8", errors="replace")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gid", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    log = run(args.gid, "logic.tcl", args.out)
    print(log)
    sys.exit("FAIL" in log or "END" not in log)
