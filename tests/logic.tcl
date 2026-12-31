# Wizard, automatic ports and validation, without windows. Run by logic.py

set out $env(ERMES_TEST_OUT)
set log [open $out/log.txt w]
proc Log { text } {
    puts $::log $text
    flush $::log
}
proc Check { name condition {detail ""} } {
    Log "[expr {$condition ? "OK  " : "FAIL"}] $name[expr {$condition ? "" : ": $detail"}]"
}
# the validation finds an error that contains this text
proc Fails { name text } {
    set errors [Ermes::Validate::Run]
    Check $name [string match "*$text*" [join $errors "|"]] "errors: $errors"
}
proc Extrude { surface vector } {
    GiD_Process Mescape Utilities Copy Surfaces Duplicate DoExtrude Volumes MaintainLayers \
        Translation FNoJoin 0,0,0 FNoJoin $vector $surface Mescape
}
proc Mesh { size } {
    set confirm [expr {[lindex [GiD_Info Mesh] 0] ? "Yes" : ""}]
    GiD_Process Mescape Meshing Generate {*}$confirm $size MeshingParametersFrom=Preferences Mescape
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
proc Near { a b {tolerance 1e-9} } {
    foreach x [concat {*}$a] y [concat {*}$b] {
        if { abs($x-$y) > $tolerance } { return 0 }
    }
    return 1
}

if { [catch {
    ################## waveguide, two volumes: 3x2x1 and 2x2x1 ##################
    GiD_Process Mescape Geometry Create Object Rectangle 0,0,0 3,2,0 escape
    Extrude 1 0,0,1
    Extrude [Surface 3 1 0.5] 2,0,0
    lassign [GiD_Geometry list volume] v1 v2
    GiD_Process Mescape Data Defaults ProblemType Yes [file rootname $env(ERMES_NEW)] escape

    Check "initial case" [expr {[Ermes::Wizard::CurrentCase] eq "waveguide"}]
    Fails "no mesh" "no tetrahedra"
    Ermes::Wizard::ApplyCase waveguide
    Ermes::Tree::Set Length_units cm
    Check "diagonal" [Near [Ermes::Wizard::Box] [expr {sqrt(25+4+1)}]] [Ermes::Wizard::Box]
    Check "free volumes" [expr {[llength [Ermes::Wizard::FreeVolumes]] == 2}]
    Ermes::Wizard::AssignMaterial Vacuum [Ermes::Wizard::FreeVolumes]
    Check "one group for the same material" [expr {[llength [Ermes::Tree::Groups material_region]] == 1}]
    Ermes::Wizard::AssignMaterial PTFE $v2
    set materials [lmap g [Ermes::Tree::Groups material_region] {
        list [Ermes::Tree::GetIn $g material] [Ermes::Wizard::GroupEntities $g]
    }]
    Check "change the material of a volume" [expr {[lsort $materials] eq [lsort [list [list Vacuum $v1] [list PTFE $v2]]]}] $materials
    Ermes::Wizard::AssignItem port_te10 [list [Surface 0 1 0.5] [Surface 5 1 0.5]] {Mod_Ein 1.0}
    set ports [Ermes::Tree::Groups Port_TE10]
    Check "a number for each port" [expr {[lmap g $ports {Ermes::Tree::GetIn $g Port_ID}] eq {1 2}}]
    Check "only the first port has input" [expr {[lmap g $ports {Ermes::Tree::GetIn $g Mod_Ein}] eq {1.0 0.0}}]
    Check "outer surfaces" [expr {[llength [Ermes::Wizard::FreeOuterSurfaces]] == 8}] [Ermes::Wizard::FreeOuterSurfaces]
    Ermes::Wizard::AssignItem pec [Ermes::Wizard::FreeOuterSurfaces] {}
    Check "no surfaces left" [expr {[llength [Ermes::Wizard::FreeOuterSurfaces]] == 0}]
    # wavelength in PTFE at 10 GHz: 2.07 cm
    Check "suggested size" [Near [Ermes::Wizard::SuggestedSize] 0.207 1e-6] [Ermes::Wizard::SuggestedSize]
    Mesh 0.5
    Check "valid case" [expr {![llength [Ermes::Validate::Run]]}] [Ermes::Validate::Run]
    lassign $ports port1 port2
    Check "corners of port 1" [Near [Ermes::Ports::TE10 $port1] {{0 0 0} {0 0 1} {0 2 0}}] [Ermes::Ports::TE10 $port1]
    Check "corners of port 2" [Near [Ermes::Ports::TE10 $port2] {{5 0 0} {5 0 1} {5 2 0}}] [Ermes::Ports::TE10 $port2]

    ################################ errors ################################
    proc With { name value text } {
        set node [Ermes::Tree::Node $name]
        set old [$node @v]
        Ermes::Tree::Set $name $value
        Fails "$name = $value" $text
        Ermes::Tree::Set $name $old
    }
    With Frequency 0 "frequency must be positive"
    With Tolerance 2 "tolerance must be"
    With Max_iterations 0 "Maximum iterations"
    Ermes::Tree::Set Initial_frequency 5
    With Frequency_mode sweep "Frequency sweep"
    Ermes::Tree::Set Initial_frequency 1
    Ermes::Tree::Set Frequency_mode sweep
    With Solving_mode Read_X "only works with one frequency"
    Ermes::Tree::Set Frequency_mode single
    With Frequency_mode complex "ports, waves and open"
    With Problem_mode Cold_plasma "Assign the volumes with plasma"
    set node [$port2 selectNodes {./value[@n='Port_ID']}]
    Ermes::Tree::SetNode $node 1
    Fails "repeated port" "have the same number"
    Ermes::Tree::SetNode $node 2
    Ermes::Tree::SetNode [$port2 selectNodes {./value[@n='Port_geometry']}] Manual
    Fails "manual port without corners" "do not define a rectangle"
    Ermes::Tree::SetNode [$port2 selectNodes {./value[@n='Port_geometry']}] Auto

    GiD_Groups create Side
    GiD_EntitiesGroups assign Side -also_its_mesh surfaces [Surface 1.5 0 0.5]
    set wave [Ermes::Tree::Assign Plane_wave Side surface {Polarization 1,0,0 Wave_vector 1,0,1}]
    Fails "polarization not perpendicular" "must be perpendicular"
    Ermes::Tree::SetNode [$wave selectNodes {./value[@n='Polarization']}] 0,0,0
    Fails "polarization zero" "can't be zero"
    $wave delete
    set voltage [Ermes::Tree::Assign Voltage_Full_wave Side surface]
    Fails "voltage without potentials" "need the potentials"
    $voltage delete
    GiD_Groups create Empty
    set empty [Ermes::Tree::Assign PEC Empty surface]
    Fails "empty group" "has no mesh"
    $empty delete
    set beam [Ermes::Tree::Assign Gaussian_beam Side surface {GB_radius_par 0}]
    Fails "beam radius" "waist radius"
    $beam delete
    set material [lindex [Ermes::Tree::Groups material_region] 0]
    set group [$material @n]
    set value [Ermes::Tree::GetIn $material material]
    $material delete
    Fails "volume without material" "have no material"
    Ermes::Tree::Assign material_region $group volume [list material $value]
    GiD_Groups create All
    GiD_EntitiesGroups assign All -also_its_mesh volumes [list $v1 $v2]
    set repeated [Ermes::Tree::Assign material_region All volume {material Air}]
    Fails "volume with two materials" "more than one material"
    $repeated delete
    Check "valid again" [expr {![llength [Ermes::Validate::Run]]}] [Ermes::Validate::Run]

    ################################ other cases ################################
    Ermes::Wizard::ApplyCase eddy
    Check "eddy currents" [expr {[Ermes::Wizard::CurrentCase] eq "eddy" && [Ermes::Tree::Get Frequency] == 50}]
    Ermes::Wizard::AssignItem coil $v2 {Ja 1e6 J_origin 4,1,0 J_axis 0,0,1}
    set coil [Ermes::Tree::Groups Current_density]
    Check "coil" [expr {[Ermes::Tree::GetIn $coil J_type] eq "axisymmetric" && [Ermes::Tree::GetIn $coil J_origin] eq "4,1,0"}]
    Ermes::Wizard::ApplyCase electrostatic
    Check "electrostatic" [expr {[Ermes::Wizard::CurrentCase] eq "electrostatic"}]
    Check "conditions of other modes are not used" [expr {![llength [Ermes::Tree::ActiveGroups Port_TE10]]
        && [llength [Ermes::Tree::Groups Port_TE10]] == 2}]

    ######################## geometry of rotated ports ########################
    # rectangle 2x0.7 rotated, with the mesh of a grid
    set coords [dict create]
    set u {0.6 0.8 0.0}
    set v {-0.48 0.36 0.8}
    set faces [list]
    for {set j 0} {$j <= 4} {incr j} {
        for {set i 0} {$i <= 6} {incr i} {
            set id [expr {$j*7+$i+1}]
            dict set coords $id [lmap a $u b $v o {5 6 7} {expr {$o+$a*2.0*$i/6+$b*0.7*$j/4}}]
            if { $i < 6 && $j < 4 } {
                lappend faces [list $id [expr {$id+1}] [expr {$id+8}]] [list $id [expr {$id+8}] [expr {$id+7}]]
            }
        }
    }
    lassign [Ermes::Ports::Rectangle $faces $coords] origin height width
    # the main component of the height, 0.8 in Z, must be positive
    Check "rotated rectangle" [expr {[Near $origin {5 6 7} 1e-9] && [Near $height {4.664 6.252 7.56} 1e-9]
        && [Near $width {6.2 7.6 7} 1e-9]}] "$origin $height $width"
    Check "not a rectangle" [catch { Ermes::Ports::Rectangle [lrange $faces 0 end-3] $coords }]
    # ring of radius 0.4 and 1 around 1,2,3
    set coords [dict create]
    set faces [list]
    set n 24
    for {set i 0} {$i < $n} {incr i} {
        set angle [expr {6.283185307179586*$i/$n}]
        foreach {offset radius} [list 1 0.4 [expr {$n+1}] 1.0] {
            dict set coords [expr {$offset+$i}] [lmap a $u b $v o {1 2 3} {expr {$o+$radius*($a*cos($angle)+$b*sin($angle))}}]
        }
        set k [expr {($i+1)%$n}]
        lappend faces [list [expr {$i+1}] [expr {$n+1+$i}] [expr {$n+1+$k}]] [list [expr {$i+1}] [expr {$n+1+$k}] [expr {$k+1}]]
    }
    set ring [Ermes::Ports::Ring $faces $coords]
    Check "ring" [Near $ring {{1 2 3} 0.8 2.0} 1e-9] $ring
    Check "sector of a ring" [catch { Ermes::Ports::Ring [lrange $faces 0 end-6] $coords }]
}] } {
    Log "FAIL unexpected error: $::errorInfo"
}
Log END
GiD_Process Mescape Quit No
