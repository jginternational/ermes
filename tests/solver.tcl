# Writes models with known solution, set up with the procedures of the wizard. Run by solver.py

set out $env(ERMES_TEST_OUT)
set log [open $out/log.txt w]
proc Log { text } {
    puts $::log $text
    flush $::log
}
proc Surface { x y z } {
    foreach id [GiD_Geometry list surface] {
        lassign [GiD_Geometry get surface $id label_position] a b c
        if { abs($a-$x)+abs($b-$y)+abs($c-$z) < 1e-6 } {
            return $id
        }
    }
    error "surface $x $y $z not found"
}
# box from the origin, the problemtype is loaded after creating it
proc Box { a b c } {
    GiD_Process Mescape Files New No escape
    GiD_Process Mescape Geometry Create Object Rectangle 0,0,0 $a,$b,0 escape
    GiD_Process Mescape Utilities Copy Surfaces Duplicate DoExtrude Volumes MaintainLayers \
        Translation FNoJoin 0,0,0 FNoJoin 0,0,$c 1 Mescape
    GiD_Process Mescape Data Defaults ProblemType Yes [file rootname $::env(ERMES_NEW)] escape
}
proc Write { name size } {
    GiD_Process Mescape Meshing Generate $size MeshingParametersFrom=Preferences Mescape
    set errors [Ermes::Validate::Run]
    if { [llength $errors] } {
        error "$name: $errors"
    }
    file mkdir $::out/$name
    GiD_Process Mescape Files SaveAs $::out/$name/$name.gid escape
    GiD_Process Mescape Files WriteCalcFile $::out/$name/$name.gid/$name.dat escape
    Log "written $name"
}

if { [catch {
    # empty rectangular waveguide of 2x1x5 cm at 10 GHz (cut-off of TE10: 7.5 GHz)
    Box 2 1 5
    Ermes::Wizard::ApplyCase waveguide
    Ermes::Tree::Set Length_units cm
    Ermes::Tree::Set Output_format Ascii
    Ermes::Wizard::AssignMaterial Vacuum [Ermes::Wizard::FreeVolumes]
    Ermes::Wizard::AssignItem port_te10 [list [Surface 1 0.5 0] [Surface 1 0.5 5]] {Mod_Ein 1.0}
    Ermes::Wizard::AssignItem pec [Ermes::Wizard::FreeOuterSurfaces] {}
    Write waveguide 0.25

    # plates at 0 and 10 V separated 2 mm
    Box 5 5 2
    Ermes::Wizard::ApplyCase electrostatic
    Ermes::Tree::Set Length_units mm
    Ermes::Tree::Set Output_format Ascii
    Ermes::Wizard::AssignMaterial Vacuum [Ermes::Wizard::FreeVolumes]
    Ermes::Wizard::AssignItem voltage [Surface 2.5 2.5 0] {Voltage 0.0}
    Ermes::Wizard::AssignItem voltage [Surface 2.5 2.5 2] {Voltage 10.0}
    Write capacitor 0.7
}] } {
    Log "FAIL $::errorInfo"
}
Log END
GiD_Process Mescape Quit No
