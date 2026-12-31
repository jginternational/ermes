# Geometry of the waveguide ports, computed from the mesh of the assigned surface

namespace eval ::Ermes::Ports {}


proc ::Ermes::Ports::Sub { a b } {
    return [lmap x $a y $b {expr {$x-$y}}]
}
proc ::Ermes::Ports::Dot { a b } {
    set sum 0.0
    foreach x $a y $b { set sum [expr {$sum+$x*$y}] }
    return $sum
}
proc ::Ermes::Ports::Cross { a b } {
    lassign $a ax ay az
    lassign $b bx by bz
    return [list [expr {$ay*$bz-$az*$by}] [expr {$az*$bx-$ax*$bz}] [expr {$ax*$by-$ay*$bx}]]
}
proc ::Ermes::Ports::Norm { a } {
    return [expr {sqrt([Dot $a $a])}]
}
proc ::Ermes::Ports::AddScaled { a s b } {
    return [lmap x $a y $b {expr {$x+$s*$y}}]
}

# faces: list of {n1 n2 n3}; returns the closed loops of nodes of the free boundary
proc ::Ermes::Ports::BoundaryLoops { faces } {
    set count [dict create]
    foreach face $faces {
        lassign $face a b c
        foreach edge [list [list $a $b] [list $b $c] [list $c $a]] {
            dict incr count [lsort -integer $edge]
        }
    }
    set neighbours [dict create]
    dict for {edge times} $count {
        if { $times == 1 } {
            lassign $edge a b
            dict lappend neighbours $a $b
            dict lappend neighbours $b $a
        }
    }
    set loops [list]
    set visited [dict create]
    foreach start [dict keys $neighbours] {
        if { [dict exists $visited $start] } continue
        set loop [list]
        set pending [list $start]
        while { [llength $pending] } {
            set node [lindex $pending end]
            set pending [lrange $pending 0 end-1]
            if { [dict exists $visited $node] } continue
            dict set visited $node 1
            lappend loop $node
            lappend pending {*}[dict get $neighbours $node]
        }
        lappend loops $loop
    }
    return $loops
}

proc ::Ermes::Ports::Farthest { points from } {
    set best -1.0
    set found ""
    foreach p $points {
        set d [Norm [Sub $p $from]]
        if { $d > $best } {
            set best $d
            set found $p
        }
    }
    return $found
}

# faces: list of {n1 n2 n3}; coords: dict node -> {x y z}
proc ::Ermes::Ports::Area { faces coords } {
    set area 0.0
    foreach face $faces {
        lassign $face a b c
        set pa [dict get $coords $a]
        set area [expr {$area+0.5*[Norm [Cross [Sub [dict get $coords $b] $pa] [Sub [dict get $coords $c] $pa]]]}]
    }
    return $area
}

# Returns {origin height width}: three corners, as the solver expects them.
# The short side is the height (direction of E). It always points to the positive side of
# its main axis, so that parallel ports share the same phase reference.
proc ::Ermes::Ports::Rectangle { faces coords } {
    set loops [BoundaryLoops $faces]
    if { [llength $loops] != 1 } {
        error [= "the surface is not a single rectangle"]
    }
    set points [lmap node [lindex $loops 0] {dict get $coords $node}]
    # the point farthest from any point of a rectangle is a corner
    set corner [Farthest $points [lindex $points 0]]
    set opposite [Farthest $points $corner]
    set diagonal [Sub $opposite $corner]
    set length [Norm $diagonal]
    # and the other two corners are the farthest from the diagonal, one on each side
    set reference ""
    set best(1) 0.0
    set best(-1) 0.0
    foreach p $points {
        set normal [Cross $diagonal [Sub $p $corner]]
        set d [expr {[Norm $normal]/$length}]
        if { $d < 1e-9*$length } continue
        if { $reference eq "" } { set reference $normal }
        set side [expr {[Dot $normal $reference] > 0 ? 1 : -1}]
        if { $d > $best($side) } {
            set best($side) $d
            set third($side) $p
        }
    }
    if { ![info exists third(1)] || ![info exists third(-1)] } {
        error [= "the surface is not a rectangle"]
    }
    set side_a [Sub $third(1) $corner]
    set side_b [Sub $third(-1) $corner]
    set a [Norm $side_a]
    set b [Norm $side_b]
    set area [Area $faces $coords]
    if { abs([Dot $side_a $side_b]) > 1e-3*$a*$b || abs($area-$a*$b) > 1e-3*$a*$b } {
        error [= "the surface is not a rectangle"]
    }
    if { abs($a-$b) < 1e-3*max($a,$b) } {
        error [= "the port is square, so the direction of the field is ambiguous"]
    }
    if { $a < $b } {
        set height $side_a
        set width $side_b
    } else {
        set height $side_b
        set width $side_a
    }
    set origin $corner
    foreach name {height width} {
        set main 0.0
        foreach component [set $name] {
            if { abs($component) > abs($main)*(1+1e-6) } { set main $component }
        }
        if { $main < 0 } {
            set origin [AddScaled $origin 1.0 [set $name]]
            set $name [lmap component [set $name] {expr {0.0-$component}}]
        }
    }
    return [list $origin [AddScaled $origin 1.0 $height] [AddScaled $origin 1.0 $width]]
}

# Circle through a loop of nodes that lie on it. Returns {centre radius}
proc ::Ermes::Ports::Circle { points } {
    set a [lindex $points 0]
    set b [Farthest $points $a]
    # third point: the farthest from the line a-b
    set ab [Sub $b $a]
    set best 0.0
    foreach p $points {
        set d [Norm [Cross $ab [Sub $p $a]]]
        if { $d > $best } {
            set best $d
            set c $p
        }
    }
    if { $best == 0.0 } {
        error [= "the boundary is not a circle"]
    }
    set ac [Sub $c $a]
    set normal [Cross $ab $ac]
    set n2 [Dot $normal $normal]
    set term1 [Cross $normal $ab]
    set term2 [Cross $ac $normal]
    set offset [lmap x $term1 y $term2 {expr {([Dot $ac $ac]*$x+[Dot $ab $ab]*$y)/(2.0*$n2)}}]
    set centre [AddScaled $a 1.0 $offset]
    set radius [Norm $offset]
    foreach p $points {
        if { abs([Norm [Sub $p $centre]]-$radius) > 1e-3*$radius } {
            error [= "the boundary is not a circle"]
        }
    }
    return [list $centre $radius]
}

# Returns {centre inner_diameter outer_diameter}
proc ::Ermes::Ports::Ring { faces coords } {
    set loops [BoundaryLoops $faces]
    if { [llength $loops] != 2 } {
        error [= "the surface is not a complete ring"]
    }
    set circles [list]
    foreach loop $loops {
        lappend circles [Circle [lmap node $loop {dict get $coords $node}]]
    }
    lassign [lsort -real -index 1 $circles] inner outer
    lassign $inner centre inner_radius
    lassign $outer outer_centre outer_radius
    if { [Norm [Sub $centre $outer_centre]] > 1e-3*$outer_radius } {
        error [= "the two circles are not concentric"]
    }
    return [list $centre [expr {2.0*$inner_radius}] [expr {2.0*$outer_radius}]]
}

# faces and coordinates of the mesh of a group
proc ::Ermes::Ports::GroupMesh { group } {
    set faces [Ermes::Write::GroupFaces $group]
    if { ![llength $faces] } {
        error [= "the group has no mesh"]
    }
    set coords [dict create]
    foreach face $faces {
        foreach node [lrange $face 0 2] {
            if { ![dict exists $coords $node] } {
                dict set coords $node [lindex [GiD_Info Coordinates $node mesh] 0]
            }
        }
    }
    return [list [lmap face $faces {lrange $face 0 2}] $coords]
}

# gNode: group of Port_TE10. Returns {origin height width} in model units
proc ::Ermes::Ports::TE10 { gNode } {
    if { [Ermes::Tree::GetIn $gNode Port_geometry] eq "Manual" } {
        return [lmap n {RW_origin RW_height RW_width} {Ermes::Tree::Vector [Ermes::Tree::GetIn $gNode $n]}]
    }
    return [Rectangle {*}[GroupMesh [$gNode @n]]]
}

# gNode: group of Port_TEM. Returns {centre inner_diameter outer_diameter} in model units
proc ::Ermes::Ports::TEM { gNode } {
    if { [Ermes::Tree::GetIn $gNode Port_geometry] eq "Manual" } {
        return [list [Ermes::Tree::Vector [Ermes::Tree::GetIn $gNode CC_origin]] \
            [Ermes::Tree::GetIn $gNode Inner_D] [Ermes::Tree::GetIn $gNode Exter_D]]
    }
    return [Ring {*}[GroupMesh [$gNode @n]]]
}
