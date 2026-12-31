# Access to the data tree, and procs called from ermesv2_default.spd

namespace eval ::Ermes::Tree {}

proc ::Ermes::Tree::Root {} {
    return [customlib::GetBaseRoot]
}

# dom node of a <value> that is not inside a condition
proc ::Ermes::Tree::Node { name } {
    set node [lindex [[Root] selectNodes [format_xpath {//value[@n=%s and not(ancestor::condition) and not(ancestor::blockdata)]} $name]] 0]
    if { $node eq "" } {
        error [= "Field '%s' not found in the data tree" $name]
    }
    return $node
}

# Value in SI units
proc ::Ermes::Tree::Get { name } {
    return [gid_groups_conds::convert_value_to_default [Node $name]]
}

proc ::Ermes::Tree::IsOn { name } {
    return [string is true -strict [Get $name]]
}

# parent: a <group> or <blockdata> node. Value in SI units
proc ::Ermes::Tree::GetIn { parent name } {
    set node [$parent selectNodes [format_xpath {./value[@n=%s]} $name]]
    if { $node eq "" } {
        error [= "Field '%s' not found in '%s'" $name [$parent @n]]
    }
    return [gid_groups_conds::convert_value_to_default $node]
}

proc ::Ermes::Tree::IsVisible { node } {
    foreach item [$node selectNodes {ancestor-or-self::*[@state]}] {
        if { [get_domnode_attribute $item state] eq "hidden" } {
            return 0
        }
    }
    return 1
}

# Groups assigned to a condition, also if it is hidden
proc ::Ermes::Tree::Groups { condition_name } {
    return [[Root] selectNodes [format_xpath {//condition[@n=%s]/group} $condition_name]]
}

# Groups assigned to a condition that applies to the current analysis
proc ::Ermes::Tree::ActiveGroups { condition_name } {
    set node [[Root] selectNodes [format_xpath {//condition[@n=%s]} $condition_name]]
    if { ![IsVisible $node] } {
        return [list]
    }
    return [Groups $condition_name]
}

# "x,y,z" -> {x y z}
proc ::Ermes::Tree::Vector { text } {
    set items [list]
    foreach item [split $text ","] {
        lappend items [string trim $item]
    }
    return $items
}

# Metres per model unit
proc ::Ermes::Tree::LengthFactor {} {
    set unit [Get Length_units]
    if { $unit eq "custom" } {
        return [Get custom_L_factor]
    }
    return [dict get {m 1.0 dm 0.1 cm 0.01 mm 0.001} $unit]
}

########################### procs used in the spd ###########################

proc ::Ermes::Tree::ToState { visible } {
    return [expr {$visible ? "normal" : "hidden"}]
}

proc ::Ermes::Tree::InMode { args } {
    return [ToState [expr {[Get Problem_mode] in $args}]]
}

# visible for these finite elements (electrostatics always uses its own)
proc ::Ermes::Tree::Formulation { args } {
    return [ToState [expr {[Get Problem_mode] ne "Electrostatic" && [Get Element_type] in $args}]]
}

proc ::Ermes::Tree::SymmetryIsAvailable {} {
    return [expr {[Get Problem_mode] eq "Full_wave" && ![string match "EDG_*" [Get Element_type]]}]
}

proc ::Ermes::Tree::SymmetryState {} {
    return [ToState [SymmetryIsAvailable]]
}

proc ::Ermes::Tree::IfAssigned { condition_name } {
    return [ToState [expr {[Get Problem_mode] ne "Electrostatic" && [llength [Groups $condition_name]] > 0}]]
}

proc ::Ermes::Tree::MaterialNodes {} {
    return [[Root] selectNodes {//container[@n='materials']/blockdata[@n='material']}]
}

proc ::Ermes::Tree::MaterialNames {} {
    set names [list]
    foreach node [MaterialNodes] {
        lappend names [$node @name]
    }
    return [join $names ","]
}

############################### modifications ###############################

# Sets a value and updates the visibility of the fields that depend on it
proc ::Ermes::Tree::SetNode { node value {units ""} } {
    $node setAttribute v $value
    if { $units ne "" } {
        $node setAttribute units $units
    }
    gid_groups_conds::check_node_dependencies $node
}

proc ::Ermes::Tree::Set { name value {units ""} } {
    SetNode [Node $name] $value $units
}

# Assigns a group to a condition. values: {name value name {value units} ...}
proc ::Ermes::Tree::Assign { condition_name group ov {values {}} } {
    set xpath [[[Root] selectNodes [format_xpath {//condition[@n=%s]} $condition_name]] toXPath]
    set node [gid_groups_conds::AddConditionGroupOnXPath $xpath $group]
    $node setAttribute ov $ov
    foreach {name value} $values {
        SetNode [$node selectNodes [format_xpath {./value[@n=%s]} $name]] {*}$value
    }
    return $node
}

proc ::Ermes::Tree::Refresh {} {
    if { ![GidUtils::IsTkDisabled] } {
        gid_groups_conds::actualize_conditions_window
    }
}

# Opens the tree with the given node selected
proc ::Ermes::Tree::Open { name } {
    if { [GidUtils::IsTkDisabled] } {
        return
    }
    set node [lindex [[Root] selectNodes [format_xpath {//container[@n=%s]|//condition[@n=%s]} $name $name]] 0]
    if { $node eq "" } {
        return
    }
    gid_groups_conds::open_conditions window_type_check
    gid_groups_conds::open_conditions menu -select_xpath [$node toXPath]
}
