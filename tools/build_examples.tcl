# Creates the models of the examples folder. Run by build_examples.py

set out $env(ERMES_TEST_OUT)
set log [open $out/log.txt w]
proc Log { text } {
    puts $::log $text
    flush $::log
}

################################# geometry #################################

proc Point { x y z } {
    return [GiD_Geometry create point append Layer0 $x $y $z]
}
proc Lines { points } {
    set lines [list]
    set previous [lindex $points end]
    foreach point $points {
        lappend lines [Line $previous $point]
        set previous $point
    }
    return $lines
}
# the line between two points, created only once
proc Line { a b } {
    set key [lsort -integer [list $a $b]]
    if { ![info exists ::line_ids($key)] } {
        set ::line_ids($key) [GiD_Geometry create line append stline Layer0 $a $b]
    }
    return $::line_ids($key)
}
proc Surface { lines } {
    GiD_Process Mescape Geometry Create NurbsSurface {*}$lines escape escape
    return [lindex [lsort -integer [GiD_Geometry list surface]] end]
}
proc Volume { surfaces } {
    GiD_Process Mescape Geometry Create Volume {*}$surfaces escape escape
    return [lindex [lsort -integer [GiD_Geometry list volume]] end]
}
proc Circle { x y z radius } {
    GiD_Process Mescape Geometry Create Object CirclePNR $x $y $z 0 0 1 $radius escape escape
    set line [lindex [lsort -integer [GiD_Geometry list line]] end]
    GiD_Process Mescape Geometry Delete Surfaces [lindex [lsort -integer [GiD_Geometry list surface]] end] escape
    return $line
}
# returns the new volume
proc Extrude { surface dx dy dz } {
    GiD_Process Mescape Utilities Copy Surfaces Duplicate DoExtrude Volumes MaintainLayers \
        Translation FNoJoin 0,0,0 FNoJoin $dx,$dy,$dz $surface Mescape
    return [lindex [lsort -integer [GiD_Geometry list volume]] end]
}
proc VolumeSurfaces { volume } {
    return [lmap item [lrange [GiD_Geometry get volume $volume] 2 end] {lindex $item 0}]
}
proc SurfacePoints { surface } {
    set points [list]
    foreach line [GidUtils::GetSurfaceLines $surface] {
        lappend points {*}[lrange [GiD_Geometry get line $line] 2 3]
    }
    return [lmap point [lsort -integer -unique $points] {lrange [GiD_Geometry get point $point] 1 3}]
}
# surfaces with all the points on the plane axis=value (axis: 0 1 2)
proc OnPlane { axis value } {
    set found [list]
    foreach surface [GiD_Geometry list surface] {
        set inside 1
        foreach point [SurfacePoints $surface] {
            if { abs([lindex $point $axis]-$value) > 1e-6 } {
                set inside 0
            }
        }
        if { $inside } {
            lappend found $surface
        }
    }
    return $found
}
# box with its six surfaces, returns {surfaces points}
proc BoxSurfaces { x0 y0 z0 x1 y1 z1 } {
    foreach {name x y z} [list a $x0 $y0 $z0 b $x1 $y0 $z0 c $x1 $y1 $z0 d $x0 $y1 $z0 \
            e $x0 $y0 $z1 f $x1 $y0 $z1 g $x1 $y1 $z1 h $x0 $y1 $z1] {
        set $name [Point $x $y $z]
    }
    return [lmap loop [list "$a $b $c $d" "$e $f $g $h" "$a $b $f $e" "$b $c $g $f" "$c $d $h $g" "$d $a $e $h"] {
        Surface [Lines $loop]
    }]
}

################################### data ###################################

proc Tree { args } {
    foreach {name value} $args {
        Ermes::Tree::Set $name {*}$value
    }
}
proc Start {} {
    GiD_Process Mescape Files New No escape
    array unset ::line_ids
}
proc Load { case units } {
    GiD_Process Mescape Data Defaults ProblemType Yes [file rootname $::env(ERMES_NEW)] escape
    Ermes::Wizard::ApplyCase $case
    Ermes::Tree::Set Length_units $units
}
proc Item { name entities args } {
    Ermes::Wizard::AssignItem $name $entities $args
}
proc Metal {} {
    Ermes::Wizard::AssignItem pec [Ermes::Wizard::FreeOuterSurfaces] {}
}
proc MaterialValues { name args } {
    foreach node [Ermes::Tree::MaterialNodes] {
        if { [$node @name] eq $name } {
            foreach {field value} $args {
                Ermes::Tree::SetNode [$node selectNodes [format_xpath {./value[@n=%s]} $field]] $value
            }
        }
    }
}
# the size of a volume does not reach its boundary, so it is assigned also to its surfaces
proc SizeOf { over size entities } {
    if { $over eq "volume" } {
        GiD_MeshData size volumes $size $entities
        set entities [lsort -integer -unique [concat {*}[lmap id $entities {VolumeSurfaces $id}]]]
    }
    GiD_MeshData size surfaces $size $entities
}
proc Finish { name size } {
    GiD_Process Mescape Meshing Generate $size MeshingParametersFrom=Preferences Mescape
    set errors [Ermes::Validate::Run]
    if { [llength $errors] } {
        error "$name: $errors"
    }
    GiD_Process 'Rotate Angle 225 30 escape 'Zoom Frame escape
    GiD_Process Mescape Files SaveAs $::out/$name.gid escape
    GiD_Process Mescape Files WriteCalcFile
    Log "written $name: [GiD_Info Mesh NumElements Tetrahedra] tetrahedra"
}

################################### cases ###################################

# waveguide WR-90, in mm
set a 22.86
set b 10.16

proc Case_Dielectric_Window {} {
    global a b
    set face [Surface [Lines [list [Point 0 0 0] [Point $a 0 0] [Point $a $b 0] [Point 0 $b 0]]]]
    Extrude $face 0 0 20
    set window [Extrude [OnPlane 2 20] 0 0 6]
    Extrude [OnPlane 2 26] 0 0 20
    Load waveguide mm
    Ermes::Wizard::AssignMaterial PTFE $window
    Ermes::Wizard::AssignMaterial Vacuum [Ermes::Wizard::FreeVolumes]
    Item port_te10 [list [OnPlane 2 0] [OnPlane 2 46]] Mod_Ein 1.0
    Metal
    Tree Element_type EDG_2nd
    Finish Dielectric_Window 3
}

proc Case_Waveguide_Bend {} {
    global a b
    # 90 degrees in the plane H, with the outer corner cut
    set cut 13
    set end [expr {$a+30}]
    set points [list]
    foreach {x y} [list 0 0 30 0 [expr {$end-$cut}] 0 $end $cut $end $end 30 $end 30 $a 0 $a] {
        if { "$x $y" ne "30 0" } {
            lappend points [Point $x $y 0]
        }
    }
    Extrude [Surface [Lines $points]] 0 0 $b
    Load waveguide mm
    Ermes::Wizard::AssignMaterial Vacuum [Ermes::Wizard::FreeVolumes]
    Item port_te10 [list [OnPlane 0 0] [OnPlane 1 $end]] Mod_Ein 1.0
    Metal
    Tree Element_type EDG_2nd E_t Yes
    Finish Waveguide_Bend 3.5
}

proc Case_Cavity_Sweep {} {
    global a b
    # resonant cavity between two irises
    set opening 9.0
    set l 16.5
    set t 1.0
    set y0 [expr {($a-$opening)/2}]
    set y1 [expr {($a+$opening)/2}]
    set x1 20.0
    set x2 [expr {$x1+$t}]
    set x3 [expr {$x2+$l}]
    set x4 [expr {$x3+$t}]
    set x5 [expr {$x4+20}]
    set points [list]
    foreach {x y} [list 0 0 $x1 0 $x1 $y0 $x2 $y0 $x2 0 $x3 0 $x3 $y0 $x4 $y0 $x4 0 $x5 0 \
            $x5 $a $x4 $a $x4 $y1 $x3 $y1 $x3 $a $x2 $a $x2 $y1 $x1 $y1 $x1 $a 0 $a] {
        lappend points [Point $x $y 0]
    }
    Extrude [Surface [Lines $points]] 0 0 $b
    Load waveguide mm
    Ermes::Wizard::AssignMaterial Vacuum [Ermes::Wizard::FreeVolumes]
    Item port_te10 [list [OnPlane 0 0] [OnPlane 0 $x5]] Mod_Ein 1.0
    Metal
    Tree Frequency_mode sweep Initial_frequency {9 GHz} Final_frequency {11 GHz} Step_frequency {0.1 GHz}
    Finish Cavity_Sweep 1.8
}

proc Case_Horn_Antenna {} {
    global a b
    # pyramidal horn that radiates to the air through a metal wall
    set x0 [expr {-$a/2}]; set x1 [expr {$a/2}]; set y0 [expr {-$b/2}]; set y1 [expr {$b/2}]
    set back [list [Point $x0 $y0 -70] [Point $x1 $y0 -70] [Point $x1 $y1 -70] [Point $x0 $y1 -70]]
    set throat [list [Point $x0 $y0 -50] [Point $x1 $y0 -50] [Point $x1 $y1 -50] [Point $x0 $y1 -50]]
    set mouth [list [Point -30 -22 0] [Point 30 -22 0] [Point 30 22 0] [Point -30 22 0]]
    set wall [list [Point -55 -50 0] [Point 55 -50 0] [Point 55 50 0] [Point -55 50 0]]
    set front [list [Point -55 -50 70] [Point 55 -50 70] [Point 55 50 70] [Point -55 50 70]]
    proc Tube { from to } {
        set surfaces [list]
        for { set i 0 } { $i < 4 } { incr i } {
            set j [expr {($i+1)%4}]
            lappend surfaces [Surface [Lines [list [lindex $from $i] [lindex $from $j] [lindex $to $j] [lindex $to $i]]]]
        }
        return $surfaces
    }
    set port [Surface [Lines $back]]
    set neck [Surface [Lines $throat]]
    set aperture [Surface [Lines $mouth]]
    set outside [Surface [Lines $front]]
    set screen [Surface [concat [Lines $wall] [Lines $mouth]]]
    Volume [concat $port $neck [Tube $back $throat]]
    Volume [concat $neck $aperture [Tube $throat $mouth]]
    set sides [Tube $wall $front]
    Volume [concat $aperture $screen $outside $sides]
    Load waveguide mm
    Ermes::Wizard::AssignMaterial Vacuum [Ermes::Wizard::FreeVolumes]
    Item port_te10 $port Mod_Ein 1.0
    Item open [concat $outside $sides]
    Metal
    Tree E_t Yes Poynting_vector Yes
    SizeOf surface 2.5 [list $aperture $neck $port]
    Finish Horn_Antenna 4.5
}

proc Case_Coaxial_Bead {} {
    # 50 ohm line with a PTFE bead
    Extrude [Surface [list [Circle 0 0 0 1.5] [Circle 0 0 0 3.45]]] 0 0 15
    set bead [Extrude [OnPlane 2 15] 0 0 10]
    Extrude [OnPlane 2 25] 0 0 15
    Load waveguide mm
    Ermes::Tree::Set Frequency 4 GHz
    Ermes::Wizard::AssignMaterial PTFE $bead
    Ermes::Wizard::AssignMaterial Vacuum [Ermes::Wizard::FreeVolumes]
    Item port_tem [list [OnPlane 2 0] [OnPlane 2 40]] Mod_Ein 1.0
    Metal
    Finish Coaxial_Bead 0.7
}

proc Case_Induction_Heating {} {
    # aluminium disc heated by a coil, in an air box with metal walls
    set disc [Extrude [Surface [Circle 0 0 0 50]] 0 0 6]
    set coil [Extrude [Surface [list [Circle 0 0 12 20] [Circle 0 0 12 40]]] 0 0 12]
    set box [BoxSurfaces -150 -150 -120 150 150 140]
    set air [Volume [concat $box [VolumeSurfaces $disc] [VolumeSurfaces $coil]]]
    Load eddy mm
    Ermes::Tree::Set Frequency 200 Hz
    Ermes::Wizard::AssignMaterial Aluminium $disc
    Ermes::Wizard::AssignMaterial Vacuum [list $coil $air]
    Item coil $coil Ja 2e6 J_origin 0,0,0 J_axis 0,0,1
    Metal
    set group [Ermes::Wizard::NewGroup "Heated disc" volume $disc]
    Ermes::Tree::Assign Volume_integral $group volume {Volume_ID 1}
    SizeOf volume 2.5 $disc
    SizeOf volume 4 $coil
    Finish Induction_Heating 25
}

proc Case_Capacitor_Two_Layers {} {
    # 100 V between two plates, with PTFE and alumina between them
    set face [Surface [Lines [list [Point 0 0 0] [Point 20 0 0] [Point 20 20 0] [Point 0 20 0]]]]
    set lower [Extrude $face 0 0 2]
    set upper [Extrude [OnPlane 2 2] 0 0 3]
    Load electrostatic mm
    Ermes::Wizard::AssignMaterial PTFE $lower
    Ermes::Wizard::AssignMaterial Alumina $upper
    Item voltage [OnPlane 2 0] Voltage 0.0
    Item voltage [OnPlane 2 5] Voltage 100.0
    Finish Capacitor_Two_Layers 1.2
}

proc WarnWin { text args } { Log "WARNING $text" }
if { [catch {
    Start
    Case_$env(EXAMPLE)
}] } {
    Log "ERROR $::errorInfo"
}
Log END
GiD_Process Mescape Quit No
