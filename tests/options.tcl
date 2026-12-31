# Writes models with known solution for the options of ERMES 20.0.6. Run by options.py

set out $env(ERMES_TEST_OUT)
set log [open $out/log.txt w]
proc Log { text } {
    puts $::log $text
    flush $::log
}
proc WarnWin { text args } {
    Log "FAIL warning: $text"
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
proc Extrude { surface vector } {
    GiD_Process Mescape Utilities Copy Surfaces Duplicate DoExtrude Volumes MaintainLayers \
        Translation FNoJoin 0,0,0 FNoJoin $vector $surface Mescape
}
proc Rectangle { a b } {
    GiD_Process Mescape Files New No escape
    GiD_Process Mescape Geometry Create Object Rectangle 0,0,0 $a,$b,0 escape
}
# the problemtype is loaded after creating the geometry
proc Load {} {
    GiD_Process Mescape Data Defaults ProblemType Yes [file rootname $::env(ERMES_NEW)] escape
}
proc T { args } {
    foreach {name value} $args {
        Ermes::Tree::Set $name {*}$value
    }
}
proc Conductivity { value } {
    foreach node [Ermes::Tree::MaterialNodes] {
        if { [$node @name] eq "Vacuum" } {
            Ermes::Tree::SetNode [$node selectNodes {./value[@n='Electric_conductivity_real']}] $value
        }
    }
}
proc Mesh { size } {
    GiD_Process Mescape Meshing Generate $size MeshingParametersFrom=Preferences Mescape
    # it has to be saved with the mesh to write the calculation files
    set ::model $::out/model_$::env(MODEL).gid
    GiD_Process Mescape Files SaveAs $::model escape
}
# writes the current model, with other values of the tree, in the folder $out/$name
proc Write { name args } {
    T {*}$args
    set errors [Ermes::Validate::Run]
    if { [llength $errors] } {
        error "$name: $errors"
    }
    set base [file rootname [file tail $::model]]
    file delete {*}[glob -nocomplain $::model/$base*.dat]
    GiD_Process Mescape Files WriteCalcFile
    file mkdir $::out/$name
    foreach file [glob $::model/$base*.dat] {
        file copy -force $file $::out/$name/model[string range [file tail $file] [string length $base] end]
    }
    Log "written $name"
}

if { [catch {
    switch $env(MODEL) {
        guide {
            # waveguide of 2x1x5 cm with losses, at 10 GHz
            Rectangle 2 1
            Extrude 1 0,0,5
            Load
            Ermes::Wizard::ApplyCase waveguide
            T Length_units cm Output_format Ascii Power_balance Yes
            Conductivity 0.05
            Ermes::Wizard::AssignMaterial Vacuum [Ermes::Wizard::FreeVolumes]
            Ermes::Wizard::AssignItem port_te10 [list [Surface 1 0.5 0] [Surface 1 0.5 5]] {Mod_Ein 1.0}
            Ermes::Wizard::AssignItem pec [Ermes::Wizard::FreeOuterSurfaces] {}
            Mesh 0.25
            Write iterative
            Write direct Solver Direct_solver
            Write reuse Solver Quasi_Minimal_Residual Solving_mode Read_X
            Write only_b Solving_mode Build_B
            # without program: only writes the linear system
            Write matrix Solving_mode Release Solver External_solver Solver_executable {{}} Solver_parameters {{}}
        }
        beam {
            # a wave along z returns from a metal wall at z=2 to a port tilted 30 degrees. Wavelength: 1 m
            GiD_Process Mescape Files New No escape
            GiD_Process Mescape Geometry Create Line 0,0,0 1,0,0.5773502691896258 1,0,2 0,0,2 0,0,0 Old escape escape
            GiD_Process Mescape Geometry Create NurbsSurface {*}[GiD_Geometry list line] escape escape
            Extrude 1 0,0.15,0
            Load
            T Length_units m Output_format Ascii Element_type EDG_2nd Solver Direct_solver Frequency {299.792458 MHz}
            Ermes::Wizard::AssignMaterial Vacuum [GiD_Geometry list volume]
            set walls [list [Surface 0.5 0.075 2]]
            foreach id [GiD_Geometry list surface] {
                set y [lindex [GiD_Geometry get surface $id label_position] 1]
                if { abs($y-0.075) > 0.07 } {
                    lappend walls $id
                }
            }
            Ermes::Wizard::AssignItem pec $walls {}
            set port [Ermes::Wizard::NewGroup beam surface [Surface 0.5 0.075 0.2886751345948129]]
            # a very wide beam is a plane wave
            set node [Ermes::Tree::Assign Gaussian_beam $port surface {
                GB_origin 0,0,0 GB_wave_vector 0,0,1 GB_polarization 0,1,0 GB_radius_par 1e5 GB_radius_per 1e5
            }]
            Mesh 0.1
            foreach element_type {EDG_2nd RME_2nd} {
                foreach match {Matched Standard} {
                    Ermes::Tree::SetNode [$node selectNodes {./value[@n='GB_port_match']}] $match
                    Write beam_${element_type}_$match Element_type $element_type
                }
            }
        }
        charge {
            # current of 1 A/m2 that ends inside a conductor of 1 S/m: E is -1 V/m where it flows and 0 in the rest
            Rectangle 1 1
            Extrude 1 0,0,0.5
            Extrude [Surface 0.5 0.5 0.5] 0,0,0.5
            GiD_Process Mescape Utilities Collapse model Yes escape
            Load
            T Length_units m Output_format Ascii Element_type EDG_1st Solver Direct_solver Frequency {1000 Hz}
            Conductivity 1.0
            Ermes::Wizard::AssignMaterial Vacuum [GiD_Geometry list volume]
            Ermes::Wizard::AssignItem pec [list [Surface 0.5 0.5 0] [Surface 0.5 0.5 1]] {}
            Ermes::Tree::Assign Current_density [Ermes::Wizard::NewGroup source volume 1] volume \
                {J_type cartesian Jz 1.0}
            Mesh 0.2
            Write charge_E
            Write charge_EDG_1st_On Potentials On Imp_J_charge On
            Write charge_RME_1st_On Element_type RME_1st
            Write charge_RME_1st_Off Imp_J_charge Off
        }
    }
}] } {
    Log "FAIL $::errorInfo"
}
Log END
GiD_Process Mescape Quit No
