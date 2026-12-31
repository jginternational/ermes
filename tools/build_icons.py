"""Generates the icons of the tree (images/*.svg) and of the toolbar (images/toolbar/*.svg).

Mid tones, visible on the light and dark themes of GiD.
Run:  python tools/build_icons.py
"""
from pathlib import Path

IMAGES = Path(__file__).resolve().parent.parent / "ermesv2.gid" / "images"
BLUE, ORANGE, GREY, GREEN, RED, PURPLE = "#3a8dde", "#f0902f", "#8795a3", "#2fa874", "#e2564f", "#9a66e0"


def path(d, color=BLUE, width=2, fill="none"):
    return (f'<path d="{d}" fill="{fill}" stroke="{color}" stroke-width="{width}" '
            'stroke-linecap="round" stroke-linejoin="round"/>')


def shape(d, fill):
    return f'<path d="{d}" fill="{fill}"/>'


def circle(x, y, r, color=BLUE, width=2, fill="none"):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}" stroke="{color}" stroke-width="{width}"/>'


def dot(x, y, r, color=ORANGE):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{color}"/>'


def cube(color=BLUE):
    return path("M12 3 L20 7.5 V16.5 L12 21 L4 16.5 V7.5 Z M4 7.5 L12 12 L20 7.5 M12 12 V21", color)


def plate(color):
    """Surface seen in perspective"""
    return path("M5 7 L12 3 V17 L5 21 Z", color, 2, color + "55")


WAVE = "M3 12 C5 4 8 4 10.5 12 S16 20 18.5 12 L21 6"
GRID = "M3 3.5 H21 V20.5 H3 Z M3 9 H21 M3 14.7 H21 M9 3.5 V20.5 M15 3.5 V20.5"
ARROW = "M14 12 H22 M18.5 8.5 L22 12 L18.5 15.5"

ICONS = {
    "problem": circle(12, 12, 3) + path("M12 2.5 V6 M12 18 V21.5 M2.5 12 H6 M18 12 H21.5 M5.3 5.3 L7.7 7.7 "
                                        "M16.3 16.3 L18.7 18.7 M18.7 5.3 L16.3 7.7 M7.7 16.3 L5.3 18.7", ORANGE),
    "formulation": path("M3 20 L12 4 L21 20 Z") + path("M7.5 12 H16.5 L12 20 Z", ORANGE, 1.6),
    "frequency": path(WAVE),
    "materials": path("M12 3 L21 7.5 L12 12 L3 7.5 Z", BLUE, 2, BLUE + "55") + path("M3 12 L12 16.5 L21 12", ORANGE)
                 + path("M3 16.5 L12 21 L21 16.5", GREY),
    "material": path("M12 6 L20 10 L12 14 L4 10 Z", BLUE, 2, BLUE + "55") + path("M4 14.5 L12 18.5 L20 14.5", GREY),
    "volumes": cube(),
    "volume": cube(GREY),
    "plasma": circle(12, 12, 8.5, PURPLE) + path("M12 3.5 C7 8 7 16 12 20.5 M12 3.5 C17 8 17 16 12 20.5", PURPLE, 1.5)
              + dot(12, 12, 2.4),
    "boundary": path("M12 3 L20 7.5 V16.5 L12 21 L4 16.5 V7.5 Z M12 12 L20 7.5 M12 12 V21 M4 7.5 L12 12", GREY)
                + path("M4 7.5 L12 12 V21 L4 16.5 Z", ORANGE, 2, ORANGE + "66"),
    "pec": plate(GREY) + path("M15 7 H21 M15 12 H21 M15 17 H21", GREY),
    "pmc": plate(PURPLE) + path("M16 5 V19 M20 5 V19", PURPLE),
    "tec": plate(GREEN) + path("M16 19 V6 M16 6 L13.8 9 M16 6 L18.2 9 M21 19 V9", GREEN, 1.7),
    "voltage": shape("M13.5 2 L5 13.5 H11 L9.5 22 L19 9.5 H12.5 Z", ORANGE),
    "farfield": circle(5, 12, 1.5, BLUE, 2, BLUE) + path("M9 7.5 A7 7 0 0 1 9 16.5 M13 5 A11 11 0 0 1 13 19", BLUE)
                + path("M20 3.5 V20.5", GREY, 2.4),
    "flux": plate(ORANGE) + path("M14 8 H21.5 M19 5.5 L21.5 8 L19 10.5 M14 16 H21.5 M19 13.5 L21.5 16 L19 18.5", ORANGE, 1.8),
    "periodic": path("M4 8 H19 M15.5 4.5 L19 8 L15.5 11.5", GREEN) + path("M20 16 H5 M8.5 12.5 L5 16 L8.5 19.5", GREEN),
    "import": path("M4 14 V20 H20 V14", GREY) + path("M12 3 V15 M7.5 10.5 L12 15 L16.5 10.5"),
    "port": path("M3 6 H11 V18 H3 Z", BLUE, 2, BLUE + "55") + path(ARROW, ORANGE),
    "port-rect": path("M2.5 6 H21.5 V18 H2.5 Z") + path("M12 15.5 V8.5 M12 8.5 L10 11 M12 8.5 L14 11 M7 14.5 V11 M17 14.5 V11",
                                                      ORANGE, 1.7),
    "port-coax": circle(12, 12, 9) + dot(12, 12, 3) + path("M12 6.5 V5.5 M12 18.5 V17.5 M5.5 12 H6.5 M17.5 12 H18.5", ORANGE),
    "planewave": path("M4 4 V20 M9 4 V20 M14 4 V20", BLUE) + path("M16.5 12 H22 M19.5 9 L22 12 L19.5 15", ORANGE),
    "beam": path("M3 5 C9 10 15 10 21 5 M3 19 C9 14 15 14 21 19", RED) + path("M3 12 H21", ORANGE, 1.6),
    "source": path("M7 4 C2.5 6.5 2.5 17.5 7 20 M12 4 C7.5 6.5 7.5 17.5 12 20 M17 4 C12.5 6.5 12.5 17.5 17 20", ORANGE)
              + path("M20.5 19 V6 M18 8.5 L20.5 6 L23 8.5", BLUE, 1.8),
    "results": shape("M4 13 H8 V20 H4 Z", BLUE) + shape("M10 8 H14 V20 H10 Z", GREEN) + shape("M16 4 H20 V20 H16 Z", ORANGE),
    "animation": circle(12, 12, 9) + shape("M10 7.8 L16.5 12 L10 16.2 Z", ORANGE),
    "integral": path("M16.5 4.5 C14.5 2 12.5 3.5 12 7.5 L11 16.5 C10.5 20.5 8.5 22 6.5 19.5", GREEN, 2.3),
    "solver": path("M4 4 H8 M4 4 V20 H8 M20 4 H16 M20 4 V20 H16", GREY) + dot(8.5, 8, 1.6, BLUE) + dot(12, 12, 1.6)
              + dot(15.5, 16, 1.6, BLUE),
    "advanced": path("M3 7 H21 M3 12 H21 M3 17 H21", GREY) + dot(8, 7, 2.6, BLUE) + dot(16, 12, 2.6) + dot(10, 17, 2.6, BLUE),
    "singularity": path("M4 20 V4 H20", GREY) + path("M4 4 L11 11 M11 11 V7.5 M11 11 H7.5", RED),
    "group": path("M4 7 H10 L12 9.5 H20 V19 H4 Z", ORANGE, 2, ORANGE + "44"),
    "mesh": path(GRID, BLUE, 1.6) + path("M3 14.7 L9 9 M9 14.7 L15 9 M15 14.7 L21 9 M3 9 L9 3.5 M9 20.5 L15 14.7", GREY, 1.2),
    "calculate": shape("M6 3.5 L20 12 L6 20.5 Z", GREEN),
    "wizard": path("M4 20 L14.5 9.5", GREY, 2.6) + path("M17 2.5 V7.5 M14.5 5 H19.5 M20 11 V14 M18.5 12.5 H21.5 M9 3 V6 M7.5 4.5 H10.5",
                                                         ORANGE, 1.8),
    "tree": path("M5 4 V18 H10 M5 10 H10", GREY) + shape("M3 2.5 H12 V6 H3 Z", BLUE) + shape("M11 8.3 H20 V11.8 H11 Z", BLUE)
            + shape("M11 16.2 H20 V19.8 H11 Z", ORANGE),
    "check": circle(12, 12, 9, GREEN) + path("M7.5 12.5 L10.8 15.8 L16.8 9", GREEN, 2.4),
    "delete": path("M6 6 L18 18 M18 6 L6 18", RED, 2.4),
    # cases of the wizard
    "case-waveguide": path("M2.5 9 L8 5 H21.5 V14 L16 18.5 H2.5 Z M2.5 9 H16 V18.5 M16 9 L21.5 5", BLUE, 1.3)
                      + path("M4.5 14 C5.5 10.5 7 10.5 8 14 S10.5 17 11.5 14 S13.5 11 14.3 13", ORANGE, 1.3),
    "case-eddy": path("M3 16.5 L8 13.5 H21 L16 16.5 Z M3 16.5 V19.5 H16 L21 16.5 V13.5 M16 16.5 V19.5", GREY, 1.3)
                 + path("M7 4 C5 5 5 10.5 7 11.5 M11 4 C9 5 9 10.5 11 11.5 M15 4 C13 5 13 10.5 15 11.5", ORANGE, 1.5)
                 + path("M9 15 H15", RED, 1.3),
    "case-electrostatic": path("M4 5 H20", RED, 2) + path("M4 19 H20", BLUE, 2)
                          + path("M7 8 V15.5 M5.8 14 L7 15.5 L8.2 14 M12 8 V15.5 M10.8 14 L12 15.5 L13.2 14 "
                                 "M17 8 V15.5 M15.8 14 L17 15.5 L18.2 14", ORANGE, 1.2),
}
ICONS["ico"] = ('<rect x="1" y="1" width="22" height="22" rx="5" fill="#173f6b"/>' + path(WAVE, "#ffffff", 2.4)
                + path("M3 12 H21", ORANGE, 1.2))
TOOLBAR = ["wizard", "tree", "problem", "materials", "volumes", "boundary", "port", "source", "results", "mesh",
           "check", "calculate"]


def write(file, size, body):
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 24 24">'
                    f"{body}</svg>\n", encoding="utf8", newline="\n")


for name, body in ICONS.items():
    write(IMAGES / f"{name}.svg", 18, body)
for name in TOOLBAR:
    write(IMAGES / "toolbar" / f"{name}.svg", 24, ICONS[name])
print(f"{len(ICONS)} icons, {len(TOOLBAR)} of the toolbar")
