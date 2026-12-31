# ERMES for GiD 18: redesign of the problemtype

## Goal

Replace the classic interface (`ERMES.gid`: .cnd/.mat/.prb/.bas) with a customlib
problemtype (`ermesv2.gid`) that is easier to use, without touching the solver.

Agreed with Javi (2026-12-31):

- Tree redesigned around the workflow, plus a wizard for typical cases.
- New projects only: there is no converter for classic projects.
- GiD 18.0 or later.
- Work in the branch `feature/ermes-redesign`; `ERMES-20.0.4` is not modified.
- Everything in English: interface, documentation and videos.

## Contract with the solver

The executable reads `<project>.dat` and `<project>-1.dat` ... `-19.dat`. The content must be
equivalent to that of the classic problemtype for the same data. "Equivalent" means: same
commands, same nodes and elements, same properties. The order of the elements and the
numbering of `PROPERTIES[n]`, which is internal, can change.

## Approaches considered

1. **Complete the existing tree** (1:1 copy of the classic books). Quick, but it keeps
   cryptic names and forces the user to create "materials" that are not materials.
2. **New tree with the data in the assignment itself** (chosen). Ports, waves and sources
   keep their data in the group they are applied to.
3. **Wizard only, without a tree**. Attractive for beginners, not enough for plasma or
   advanced settings.

## Tree

| Section | Content |
|---|---|
| Problem | Type of analysis and unit of the geometry |
| Formulation | Finite element, unknowns, symmetry |
| Frequency | Single, sweep or complex (hidden in electrostatics) |
| Materials | Material library |
| Volumes | Material of each volume; cold plasma region |
| Boundary conditions | PEC, PMC, TEC, voltage, open boundary, flux, periodic, imported Robin |
| Ports and incident waves | Rectangular waveguide TE10, coaxial TEM, plane wave, Gaussian beam |
| Current sources | Current density (5 types in a single condition) |
| Results | Fields to display, animation, integrals, format |
| Solver | Type, tolerance, iterations, threads |
| Advanced | Stabilization, singularities, normals, import/export |

Only what applies to the chosen mode is shown.

## Usability improvements

- **Automatic ports**: corners (TE10) and centre/diameters (coaxial) are computed from the
  assigned surface. They can also be entered by hand.
- **S-parameters from the port itself**: the surface no longer has to be assigned twice.
- **Units** in frequency, angles and voltages; the solver still receives SI.
- **Vectors** in a single field, with points picked in the model.
- **Checks before calculating**, with specific messages, before the solver starts.

## Details worth knowing

- The reader of the solver does not accept exponents (`1e-6`): numbers are always written in
  fixed notation.
- GiD runs `ermesv2.win.bat` with its own interpreter, not with `cmd`: it does not accept `%~1`.
- On an inner surface, shared by two volumes, only the face of the tetrahedron with the lower
  number is written, as the classic problemtype does.
- If a node receives several voltages, the surface comes first, then the line and then the
  point, as in the classic problemtype.
- The solver only computes the S-parameters if exactly one port has a non-zero amplitude.
- Quadratic meshes are accepted: only the four vertices are written.
- Intended difference with the classic problemtype: the animation always writes 32 steps. The
  classic one rounds the time and sometimes writes 33.

## ERMES 20.0.6

The solver and the data were updated from 20.0.4 to 20.0.6:

- New options: `Direct` solver, charge of the current sources (only with potentials), power
  balance, absorption of the Gaussian beam matched to its direction, and the mode that only
  writes the B vector.
- The mode that reuses the saved solution is now `Read_X` in the input file. The solver itself
  does what each mode needs, so the file always ends with `Build`.
- The version of the data tree is 3.1: GiD adds the new fields to the models saved with 3.0.
  Their Gaussian beams change to the matched absorption; `Normal incidence` is the old one.
- Default threads and report interval are those of the classic problemtype: 12 and 500.

## Out of scope

Converter for classic projects, changes in the solver, translation of the manual.
