# Examples

Open them in GiD with *Files > Open* (`ermesv2` must be in the `problemtypes` folder of GiD).
They are saved without mesh: generate it with the size that GiD proposes and calculate.

| Model | What it shows | Expected result |
|---|---|---|
| `Dielectric_Window` | WR-90 waveguide with a 6 mm PTFE window, 10 GHz, 2nd order | S11 = 0.491 (theory 0.491) |
| `Waveguide_Bend` | 90° mitred bend, wave in time E(t) | S11 = 0.09, S21 = 0.996 |
| `Cavity_Sweep` | Cavity between two irises, sweep from 9 to 11 GHz | Resonance near 10.15 GHz; S parameters in `Integrals`, without fields to draw. Several minutes |
| `Horn_Antenna` | Horn that radiates through an open boundary, E(t) and Poynting vector | S11 = 0.10 |
| `Coaxial_Bead` | 50 ohm coaxial line with a 10 mm PTFE bead, 4 GHz | S11 = 0.329 (theory 0.335) |
| `Induction_Heating` | Coil over an aluminium disc, 200 Hz, integral in the disc | 0.76 W = half of `E.J*` (0.75 with a model of coupled rings) |
| `Capacitor_Two_Layers` | PTFE and alumina between electrodes at 100 V | E = 37838 and 8108 V/m, as in theory |
| `Microwave_Filter`, `Eddy_Currents`, `SAM-Head` | The three examples of ERMES 20.0.4 with the new problemtype | Same input files as with the classic problemtype |

`tools/build_examples.py` creates, solves and checks the first seven again. The last three come
from `tests/examples.py`, which leaves each model in `<out>/<name>/model` (there with the full path of the problemtype).
