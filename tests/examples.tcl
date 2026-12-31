# Repeats one production example with ermesv2, on the same mesh. Run by examples.py

set out $env(ERMES_TEST_OUT)
set log [open $out/log.txt w]
proc Log { text } {
    puts $::log $text
    flush $::log
}
proc Load { path } {
    GiD_Process Mescape Data Defaults ProblemType Yes [file rootname $path] escape
}
proc Write { kind } {
    set files [file rootname [GiD_Info Project ModelName]].gid/$::name
    file delete {*}[glob -nocomplain $files*.dat]
    GiD_Process Mescape Files WriteCalcFile
    foreach file [glob $files*.dat] {
        file copy -force $file $::out/$::name-$kind[string range [file tail $file] [string length $::name] end]
    }
    Log "written $kind"
}
# the mesh already exists, so the groups must include it
proc Assign { condition over ids args } {
    set title [dict get {
        material_region Material PEC "Metal wall" Port_TE10 Port Current_density Coil Voltage_Full_wave Voltage
        Plane_wave "Plane wave" PMC Symmetry
    } $condition]
    set group [Ermes::Wizard::NewGroup $title $over $ids]
    GiD_EntitiesGroups assign $group -also_its_mesh ${over}s $ids
    Ermes::Tree::Assign $condition $group $over $args
}
proc Material { volume material } {
    Assign material_region volume $volume material $material
}
proc T { args } {
    foreach {name value} $args {
        Ermes::Tree::Set $name $value
    }
}

if { [catch {
    set name $env(EXAMPLE)
    GiD_Process Mescape Files Read $out/$name.gid escape
    set size [GiD_Info Project LastElementSize]
    # the classic problemtype does not need to be installed in this GiD
    GiD_Process Mescape Data Defaults TransfProblem [file rootname $env(ERMES_CLASSIC)] escape
    # classic data that is needed after changing the problemtype
    set surfaces [dict create]
    foreach condition [GiD_Info conditions over_surface] {
        foreach item [GiD_Info conditions $condition geometry] {
            dict lappend surfaces $condition [lindex $item 1]
        }
    }
    GiD_Process Mescape Meshing Generate {*}[expr {[lindex [GiD_Info Mesh] 0] ? "Yes" : ""}] $size MeshingParametersFrom=Model Mescape
    Log "mesh [GiD_Info Mesh NumElements Tetrahedra] tetrahedra, quadratic [GiD_Info Project Quadratic]"
    Write classic
    Load $env(ERMES_NEW)
    proc WarnWin { text args } { Log "WARNING $text" }
    set metal "Perfect_Electric_Conductor_(PEC)"
    switch $name {
        Inductive_Filter {
            Ermes::Wizard::ApplyCase waveguide
            T Frequency 9 Element_type RME_2nd B No J No Poynting_vector Yes Power_balance Yes E_t Yes H_t Yes
            Material 1 Vacuum
            Assign PEC surface [dict get $surfaces $metal]
            # the automatic geometry starts at the opposite corner, that is equivalent
            Assign Port_TE10 surface 59 Port_ID 1 Mod_Ein 1.0 Port_geometry Manual \
                RW_origin 0,0,0 RW_height 0,0,0.01016 RW_width 0,-0.02286,0
            Assign Port_TE10 surface 60 Port_ID 2 Mod_Ein 0.0 Port_geometry Manual \
                RW_origin 0.16,0,0 RW_height 0.16,0,0.01016 RW_width 0.16,-0.02286,0
        }
        Eddy_Currents {
            Ermes::Wizard::ApplyCase eddy
            T E No H No Lorentz_force No B_t Yes J_t Yes
            set plate [lindex [Ermes::Tree::MaterialNodes] [lsearch [split [Ermes::Tree::MaterialNames] ,] Dielectric]]
            foreach {field value} {Electric_conductivity_real 1e6 Electric_permittivity_real 1.1} {
                Ermes::Tree::SetNode [$plate selectNodes [format_xpath {./value[@n=%s]} $field]] $value
            }
            Material 2 Dielectric
            Material 3 Vacuum
            Material 4 Vacuum
            Assign PEC surface [dict get $surfaces $metal]
            Assign Current_density volume 3 J_type axisymmetric Ja 1e3 J_origin 0,0,0 J_axis 0,0,1
        }
        Scattering {
            Ermes::Wizard::ApplyCase eddy
            T B No J No Poynting_vector Yes Lorentz_force No E_t Yes H_t Yes
            Ermes::Tree::Set Frequency 1 GHz
            set sphere [lindex [Ermes::Tree::MaterialNodes] [lsearch [split [Ermes::Tree::MaterialNames] ,] Dielectric]]
            foreach {field value} {Electric_conductivity_real 0.01 Electric_permittivity_real 2.0} {
                Ermes::Tree::SetNode [$sphere selectNodes [format_xpath {./value[@n=%s]} $field]] $value
            }
            Material 1 Vacuum
            Material 2 Dielectric
            Assign PMC surface [dict get $surfaces "Perfect_Magnetic_Conductor_(PMC)"]
            Assign Voltage_Full_wave surface [dict get $surfaces Surface_Voltage_Full_wave]
            Assign Plane_wave surface [dict get $surfaces Robin_condition_Full_wave] \
                Polarization 0,1,0 Wave_vector 0,0,-1
        }
    }
    Write new
    # the model with the new problemtype is kept
    file mkdir $out/model
    GiD_Process Mescape Files SaveAs $out/model/$name.gid escape
}] } {
    Log "ERROR $::errorInfo"
}
Log END
GiD_Process Mescape Quit No
