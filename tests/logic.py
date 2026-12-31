"""Runs logic.tcl in GiD:  python tests/logic.py --gid "E:/GiD/GiD 18.0" --out <folder>"""
import argparse
import os
import re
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


def make_portable(model):
    """A model saved with the full path of the problemtype will look for it in the problemtypes folder"""
    file = model / f"{model.stem}.geo"
    data = file.read_bytes()
    # header: two texts, each one with its length (final zero included) before it
    start = 4 + int.from_bytes(data[:4], "little")
    end = start + 4 + int.from_bytes(data[start:start + 4], "little")
    name = data[start + 4:end - 1].decode().split("/")[-1].encode() + b"\0"
    file.write_bytes(data[:start] + len(name).to_bytes(4, "little") + name + data[end:])
    # the tree keeps the folder where it was saved, that only makes sense in this computer
    tree = model / f"{model.stem}.spd"
    text = re.sub(r'(n="spd_file" v=")[^"]*/', r"\1", tree.read_text(encoding="utf8"))
    tree.write_text(text, encoding="utf8", newline="\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gid", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    log = run(args.gid, "logic.tcl", args.out)
    print(log)
    sys.exit("FAIL" in log or "END" not in log)
