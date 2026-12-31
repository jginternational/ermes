# ERMES

ERMES is an open-source finite element code that solves Maxwell's equations in the frequency
domain, from electrostatics and eddy currents to waveguides, antennas and plasma. This
repository contains its interface for the pre- and postprocessor
[GiD](https://www.gidsimulation.com).

- Project page, with videos: https://jginternational.github.io/ermes/
- ERMES, its source code and its manual: https://github.com/Ruben-Otin/ERMES-20.0.6
- News and publications: https://ruben-otin.blogspot.com/

## Problemtype for GiD

`ermesv2.gid` is the GiD interface of ERMES 20.0.6. It needs GiD 18.0 or later.

1. Copy the folder `ermesv2.gid` (or a link to it) to the `problemtypes` folder of GiD.
2. Start GiD and choose it in *Data > Problem type*.
3. Open the wizard, or one of the [ten example models](examples/README.md).

The solver is included, for Windows and Linux.

- **Wizard** (*ERMES > Wizard*, or the first button of the toolbar): sets up waveguides,
  eddy currents and electrostatics step by step.
- **Data tree**: all the data, from top to bottom in the order of work. Only what applies to
  the chosen analysis is shown.
- **Check data**: lists what is missing or wrong. It also runs before each calculation.

Projects of the classic problemtype (`ERMES.gid`) can't be opened with this one.

## Development

| Folder | Content |
|---|---|
| `ermesv2.gid/scripts/tree.tcl` | Access to the data of the tree |
| `ermesv2.gid/scripts/ports.tcl` | Corners and diameters of the ports, from the assigned surface |
| `ermesv2.gid/scripts/validate.tcl` | Checks before calculating |
| `ermesv2.gid/scripts/write/` | Writes the 20 input files of the solver |
| `ermesv2.gid/scripts/gui.tcl`, `wizard.tcl` | Menu, toolbar and wizard |
| `tools/build_spd.py` | Generates `ermesv2_default.spd`: edit this file, not the .spd |
| `tools/build_icons.py` | Generates the icons |
| `tools/build_examples.py` | Creates, solves and checks the models of `examples/` |
| `docs/` | Design and decisions |

Tests (Windows, Python 3, no windows are opened; `<out>` is any empty folder):

```
python tests/logic.py    --gid "<GiD>" --out <out>
python tests/solver.py   --gid "<GiD>" --out <out>
python tests/compare.py  --gid "<GiD>" --classic <path>/ERMES.gid --out <out>
python tests/examples.py --gid "<GiD>" --ermes <path> --out <out>
```

`logic` checks the wizard, the automatic ports and the validation. `solver` solves two models
with known solution. `compare` writes the same cases with the classic problemtype and this one.
`examples` repeats the three examples of ERMES 20.0.6; `<path>` is the folder that has
`Examples` and `ERMES_20.0.6`. The classic problemtype must also be the 20.0.6 one.

## Citation

Publications that use ERMES must cite:

> R. Otin, "ERMES 20.0: Open-source finite element tool for computational electromagnetics in
> the frequency domain", *Computer Physics Communications*, Vol. 310, 109521, 2025.

## License

ERMES is distributed under the BSD 2-Clause license, Copyright (c) 2013 Ruben Otin, CIMNE.
The licenses of the libraries inside the solver are in `ermesv2.gid/exec/licenses`.
