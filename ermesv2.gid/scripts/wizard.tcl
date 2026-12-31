# Wizard: sets up a typical case step by step.
#
# It writes directly in the data tree, so there is nothing to apply at the end and it can be
# closed at any moment. Going back never undoes the assignments: they are listed and can be
# deleted one by one.

namespace eval ::Ermes::Wizard {
    variable window .gid.ermes_wizard
    # content frame of the current step
    variable body
    variable step 0
    variable steps {Case Settings Materials Boundaries Run}
    # variables of the widgets
    variable data
}

################################### cases ###################################

# Data of each case:
#   title, help, icon
#   tree: values of the tree that define the case
#   frequency: default frequency, empty if it is not used
#   items: kinds of assignments offered in the step of boundaries and sources
proc ::Ermes::Wizard::Cases {} {
    set high {Problem_mode Full_wave Element_type EDG_1st Potentials Off Frequency_mode single}
    set low {Problem_mode Full_wave Element_type RME_1st Potentials On Frequency_mode single Joule_heating Yes Lorentz_force Yes}
    return [dict create \
        waveguide [dict create \
            title [= "Waveguides, filters and antennas"] \
            help [= "High frequency: S-parameters and fields of devices with ports."] \
            tree $high frequency {10 GHz} items {port_te10 port_tem open pec}] \
        eddy [dict create \
            title [= "Eddy currents"] \
            help [= "Low frequency: coils, induction heating and forces."] \
            tree $low frequency {50 Hz} items {coil conductor pec}] \
        electrostatic [dict create \
            title [= "Electrostatics"] \
            help [= "Electrodes at fixed voltages, capacitors and direct currents."] \
            tree {Problem_mode Electrostatic} frequency "" items {voltage flux}]]
}

# Kinds of assignments:
#   condition, over: condition of the tree and type of entity
#   values: fixed values of the condition
#   fields: {name label default} of the values to ask
#   separate: 1 to create one group for each selected entity
proc ::Ermes::Wizard::Item { name } {
    switch $name {
        port_te10 {
            return [dict create title [= "Rectangular port (TE10)"] condition Port_TE10 over surface values {} separate 1 \
                fields [list Mod_Ein [= "Input amplitude (first port only)"] 1.0]]
        }
        port_tem {
            return [dict create title [= "Coaxial port (TEM)"] condition Port_TEM over surface values {} separate 1 \
                fields [list Mod_Ein [= "Input amplitude (first port only)"] 1.0 Epr_coax [= "Relative permittivity"] 1.0]]
        }
        open {
            return [dict create title [= "Open boundary"] condition Far_field over surface values {} separate 0 fields {}]
        }
        pec {
            return [dict create title [= "Metal wall (PEC)"] condition PEC over surface values {} separate 0 fields {}]
        }
        coil {
            return [dict create title [= "Coil around an axis"] condition Current_density over volume separate 0 \
                values {J_type axisymmetric} \
                fields [list Ja [= "Current density (A/m2)"] 1.0e6 J_origin [= "Point of the axis"] 0.0,0.0,0.0 \
                    J_axis [= "Direction of the axis"] 0.0,0.0,1.0]]
        }
        conductor {
            return [dict create title [= "Straight conductor"] condition Current_density over volume separate 0 \
                values {J_type cartesian} \
                fields [list Jx [= "Current density X (A/m2)"] 0.0 Jy [= "Current density Y (A/m2)"] 0.0 \
                    Jz [= "Current density Z (A/m2)"] 1.0e6]]
        }
        voltage {
            return [dict create title [= "Electrode"] condition Voltage_Electrostatic over surface values {} separate 0 \
                fields [list Voltage [= "Voltage (V)"] 0.0]]
        }
        flux {
            return [dict create title [= "Injected current"] condition Flux_electrostatic over surface values {} separate 0 \
                fields [list Flux [= "Current density (A/m2)"] 0.0]]
        }
    }
    error "unknown item '$name'"
}

# Case that corresponds to the current data of the tree
proc ::Ermes::Wizard::CurrentCase {} {
    if { [Ermes::Tree::Get Problem_mode] eq "Electrostatic" } {
        return electrostatic
    }
    if { [Ermes::Tree::Get Potentials] eq "On" } {
        return eddy
    }
    return waveguide
}

proc ::Ermes::Wizard::ApplyCase { case } {
    set info [dict get [Cases] $case]
    foreach {name value} [dict get $info tree] {
        Ermes::Tree::Set $name $value
    }
    if { [dict get $info frequency] ne "" } {
        Ermes::Tree::Set Frequency {*}[dict get $info frequency]
    }
}

############################ geometry and groups ############################

proc ::Ermes::Wizard::Volumes {} {
    return [GiD_Geometry list volume 1:end]
}

# Volumes without material
proc ::Ermes::Wizard::FreeVolumes {} {
    set used [list]
    foreach condition_name {material_region plasma_region} {
        foreach gNode [Ermes::Tree::ActiveGroups $condition_name] {
            lappend used {*}[GroupEntities $gNode]
        }
    }
    return [lmap id [Volumes] {expr {$id in $used ? [continue] : $id}}]
}

# Surfaces that belong to only one volume and do not have any condition
proc ::Ermes::Wizard::FreeOuterSurfaces {} {
    set count [dict create]
    foreach volume [Volumes] {
        foreach item [lrange [GiD_Geometry get volume $volume] 2 end] {
            dict incr count [lindex $item 0]
        }
    }
    set used [list]
    foreach condition [[Ermes::Tree::Root] selectNodes {//condition[@ovm='face_element' or @ovm='node']}] {
        if { [$condition @n] in {Surface_integral Singularity} } continue
        foreach gNode [Ermes::Tree::ActiveGroups [$condition @n]] {
            if { [$gNode @ov ""] in {"" surface} } {
                lappend used {*}[GroupEntities $gNode surface]
            }
        }
    }
    return [lmap id [lsort -integer [dict keys $count]] {
        expr {[dict get $count $id] == 1 && $id ni $used ? $id : [continue]}
    }]
}

proc ::Ermes::Wizard::GroupEntities { gNode {over volume} } {
    set group [$gNode @n]
    if { ![GiD_Groups exists $group] } {
        return [list]
    }
    return [GiD_EntitiesGroups get $group ${over}s]
}

# Creates a group with the entities, and returns its name
proc ::Ermes::Wizard::NewGroup { name over entities } {
    set name [string map {/ - , . \" "" ' ""} $name]
    set group $name
    set number 2
    while { [GiD_Groups exists $group] } {
        set group "$name $number"
        incr number
    }
    GiD_Groups create $group
    GiD_EntitiesGroups assign $group ${over}s $entities
    return $group
}

# Each volume has only one material, so the volumes are taken out from other groups
proc ::Ermes::Wizard::AssignMaterial { material volumes } {
    if { ![llength $volumes] } {
        return
    }
    set target ""
    foreach gNode [Ermes::Tree::Groups material_region] {
        set others [lmap id [GroupEntities $gNode] {expr {$id in $volumes ? [continue] : $id}}]
        if { [Ermes::Tree::GetIn $gNode material] eq $material } {
            set target $gNode
        } elseif { ![llength $others] } {
            $gNode delete
        } elseif { [llength $others] != [llength [GroupEntities $gNode]] } {
            # a new group, because the old one could be used in other conditions
            $gNode setAttribute n [NewGroup [Ermes::Tree::GetIn $gNode material] volume $others]
        }
    }
    if { $target ne "" } {
        set volumes [lsort -integer -unique [concat [GroupEntities $target] $volumes]]
        $target delete
    }
    Ermes::Tree::Assign material_region [NewGroup $material volume $volumes] volume [list material $material]
}

# values: {name value ...}
proc ::Ermes::Wizard::AssignItem { name entities values } {
    set item [Item $name]
    set over [dict get $item over]
    set condition_name [dict get $item condition]
    if { ![llength $entities] } {
        return
    }
    set selections [list $entities]
    if { [dict get $item separate] } {
        set selections $entities
    }
    foreach selection $selections {
        set all_values [concat [dict get $item values] $values]
        if { $condition_name in {Port_TE10 Port_TEM} } {
            # S-parameters need only one port with input
            set port [NextPort]
            lappend all_values Port_ID $port
            if { $port != 1 } {
                lappend all_values Mod_Ein 0.0
            }
        }
        Ermes::Tree::Assign $condition_name [NewGroup [dict get $item title] $over $selection] $over $all_values
    }
}

proc ::Ermes::Wizard::NextPort {} {
    set used [list]
    foreach condition_name {Port_TE10 Port_TEM} {
        foreach gNode [Ermes::Tree::Groups $condition_name] {
            lappend used [Ermes::Tree::GetIn $gNode Port_ID]
        }
    }
    for { set id 1 } { $id in $used && $id < 9 } { incr id } {}
    return $id
}

# Element size in model units: ten elements by wavelength, and at least 15 along the diagonal
proc ::Ermes::Wizard::SuggestedSize {} {
    lassign [Box] diagonal
    set size [expr {$diagonal/15.0}]
    if { [CurrentCase] eq "waveguide" && [Ermes::Tree::Get Frequency] > 0 } {
        set index 1.0
        foreach gNode [Ermes::Tree::ActiveGroups material_region] {
            foreach node [Ermes::Tree::MaterialNodes] {
                if { [$node @name] eq [Ermes::Tree::GetIn $gNode material] } {
                    set product [expr {[Ermes::Tree::GetIn $node Electric_permittivity_real]
                        *[Ermes::Tree::GetIn $node Magnetic_permeability_real]}]
                    set index [expr {max($index,sqrt(abs($product)))}]
                }
            }
        }
        set wavelength [expr {299792458.0/([Ermes::Tree::Get Frequency]*$index*[Ermes::Tree::LengthFactor])}]
        set size [expr {min($size,$wavelength/10.0)}]
    }
    return [format %.3g $size]
}

# Diagonal of the box that contains the points of the model
proc ::Ermes::Wizard::Box {} {
    foreach axis {x y z} {
        set $axis [list]
    }
    foreach id [GiD_Geometry list point 1:end] {
        lassign [lrange [GiD_Geometry get point $id] 1 3] a b c
        lappend x $a
        lappend y $b
        lappend z $c
    }
    if { ![llength $x] } {
        return 1.0
    }
    set sum 0.0
    foreach axis {x y z} {
        set values [lsort -real [set $axis]]
        set sum [expr {$sum+([lindex $values end]-[lindex $values 0])**2}]
    }
    return [expr {sqrt($sum)}]
}

################################### window ###################################

proc ::Ermes::Wizard::Close {} {
    variable window
    if { [winfo exists $window] } {
        destroy $window
    }
}

proc ::Ermes::Wizard::Open {} {
    variable window
    variable step
    variable data
    if { [GidUtils::IsTkDisabled] } {
        return
    }
    if { ![winfo exists $window] } {
        set step 0
        array unset data
        set data(case) [CurrentCase]
        InitWindow2 $window -title [= "ERMES wizard"] -geometryvariable PreErmesWizardWindowGeom \
            -initcommand Ermes::Wizard::Open -ontop
        if { ![winfo exists $window] } {
            return ;# windows disabled
        }
        ttk::frame $window.steps -padding 16
        ttk::separator $window.line -orient vertical
        ttk::frame $window.body -padding 16
        ttk::frame $window.buttons -padding {16 8} -style BottomFrame.TFrame
        ttk::button $window.buttons.back -text [= "Back"] -command [list Ermes::Wizard::Go -1] -style BottomFrame.TButton
        ttk::button $window.buttons.next -text [= "Next"] -command [list Ermes::Wizard::Go 1] -style BottomFrame.TButton
        ttk::button $window.buttons.close -text [= "Close"] -command Ermes::Wizard::Close -style BottomFrame.TButton
        grid $window.steps $window.line $window.body -sticky nsew
        grid $window.buttons -columnspan 3 -sticky ew
        grid $window.buttons.back $window.buttons.next $window.buttons.close -padx 6
        grid anchor $window.buttons center
        grid columnconfigure $window 2 -weight 1
        grid rowconfigure $window 0 -weight 1
        wm minsize $window 780 470
    }
    ShowStep
}

proc ::Ermes::Wizard::Go { increment } {
    variable step
    variable steps
    if { $increment > 0 && [info commands ::Ermes::Wizard::Leave[lindex $steps $step]] ne "" } {
        if { ![Leave[lindex $steps $step]] } {
            return
        }
    }
    incr step $increment
    ShowStep
}

proc ::Ermes::Wizard::ShowStep {} {
    variable window
    variable step
    variable steps
    variable body
    set titles [list [= "Case"] [= "Settings"] [= "Materials"] [= "Boundaries and sources"] [= "Mesh and run"]]
    destroy {*}[winfo children $window.steps] {*}[winfo children $window.body]
    set number 0
    foreach title $titles {
        set current [expr {$number == $step}]
        ttk::label $window.steps.n$number -text [expr {$number < $step ? "\u2713" : $number+1}] -width 3 -anchor center
        ttk::label $window.steps.t$number -text $title
        if { $current } {
            $window.steps.n$number configure -font BoldFont
            $window.steps.t$number configure -font BoldFont
        }
        grid $window.steps.n$number $window.steps.t$number -sticky w -pady 6
        incr number
    }
    set body $window.body
    ttk::label $body.title -text [lindex $titles $step] -font BigFont
    grid $body.title -sticky w -pady {0 12}
    grid columnconfigure $body 0 -weight 1
    Show[lindex $steps $step] [ttk::frame $body.content]
    grid $body.content -sticky nsew
    grid rowconfigure $body 1 -weight 1
    $window.buttons.back state [expr {$step == 0 ? "disabled" : "!disabled"}]
    $window.buttons.next state [expr {$step == [llength $steps]-1 ? "disabled" : "!disabled"}]
}

proc ::Ermes::Wizard::Image { name width } {
    return [gid_themes::ImageCreatePhoto [file join $::Ermes::problemtype_dir images $name.svg] -svg_width $width]
}

# Paragraph that adapts its lines to the width. It does not ask for any width (-width 1):
# otherwise the lines change the width, the width changes the lines, and Tk never ends
proc ::Ermes::Wizard::Text { w text } {
    ttk::label $w -text $text -justify left -width 1 -wraplength 420
    bind $w <Configure> {%W configure -wraplength %w}
    return $w
}

# Hides the wizard while the user selects in the model
proc ::Ermes::Wizard::Pick { over } {
    variable window
    set type [dict get {surface Surfaces volume Volumes} $over]
    wm withdraw $window
    set selection [GidUtils::PickEntities $type multiple [= "Select the %s in the model and press ESC to finish" [string tolower [= $type]]]]
    if { [winfo exists $window] } {
        wm deiconify $window
        raise $window
    }
    return [GidUtils::UnCompactNumberList $selection]
}

#################################### case ####################################

proc ::Ermes::Wizard::ShowCase { f } {
    variable data
    grid [Text $f.text [= "What do you want to simulate? Everything can be changed later in the data tree."]] -columnspan 2 -sticky ew -pady {0 12}
    set row 1
    dict for {name info} [Cases] {
        set data(image,$name) [Image case-$name 56]
        ttk::radiobutton $f.r$name -image $data(image,$name) -variable ::Ermes::Wizard::data(case) -value $name
        ttk::frame $f.f$name
        ttk::label $f.f$name.title -text [dict get $info title] -font BoldFont
        ttk::label $f.f$name.help -text [dict get $info help]
        grid $f.f$name.title -sticky w
        grid $f.f$name.help -sticky w
        grid $f.r$name $f.f$name -sticky w -padx 6 -pady 8
        foreach w [list $f.f$name $f.f$name.title $f.f$name.help] {
            bind $w <Button-1> [list $f.r$name invoke]
        }
        incr row
    }
    grid columnconfigure $f 1 -weight 1
}

proc ::Ermes::Wizard::LeaveCase {} {
    variable data
    if { $data(case) ne [CurrentCase] || ![info exists data(applied)] && ![llength [Ermes::Tree::Groups material_region]] } {
        ApplyCase $data(case)
        Ermes::Tree::Refresh
    }
    set data(applied) 1
    return 1
}

################################## settings ##################################

proc ::Ermes::Wizard::ShowSettings { f } {
    variable data
    set labels [list m [= "metres"] dm [= "decimetres"] cm [= "centimetres"] mm [= "millimetres"]]
    set data(units) [Ermes::Tree::Get Length_units]
    if { $data(units) eq "custom" } {
        lappend labels custom [= "custom scale"]
    }
    ttk::label $f.lunits -text [= "The geometry is drawn in"]
    ttk::combobox $f.units -values [dict values $labels] -state readonly -width 16
    $f.units set [dict get $labels $data(units)]
    bind $f.units <<ComboboxSelected>> [list apply {{labels w} {
        set ::Ermes::Wizard::data(units) [lindex [dict keys $labels] [$w current]]
        Ermes::Wizard::ShowSize
    }} $labels $f.units]
    grid $f.lunits $f.units -sticky w -padx {0 12} -pady 6
    grid [ttk::label $f.size -textvariable ::Ermes::Wizard::data(size)] -column 1 -sticky w -pady {0 10}
    ShowSize
    if { $data(case) ne "electrostatic" } {
        set node [Ermes::Tree::Node Frequency]
        set data(frequency) [$node @v]
        set data(frequency_units) [$node @units]
        ttk::label $f.lfrequency -text [= "Frequency"]
        ttk::frame $f.frequency
        ttk::entry $f.frequency.value -textvariable ::Ermes::Wizard::data(frequency) -width 12
        ttk::combobox $f.frequency.units -textvariable ::Ermes::Wizard::data(frequency_units) \
            -values {Hz kHz MHz GHz} -state readonly -width 5
        grid $f.frequency.value $f.frequency.units -padx {0 4}
        grid $f.lfrequency $f.frequency -sticky w -padx {0 12} -pady 6
    }
}

# Size of the model in metres, to detect a wrong unit
proc ::Ermes::Wizard::ShowSize {} {
    variable data
    if { $data(units) eq "custom" } {
        set factor [Ermes::Tree::LengthFactor]
    } else {
        set factor [dict get {m 1.0 dm 0.1 cm 0.01 mm 0.001} $data(units)]
    }
    set data(size) [= "Diagonal of the model: %s m" [format %.4g [expr {$factor*[Box]}]]]
}

proc ::Ermes::Wizard::LeaveSettings {} {
    variable data
    if { $data(case) ne "electrostatic" } {
        if { ![string is double -strict $data(frequency)] || $data(frequency) <= 0 } {
            WarnWin [= "The frequency must be a positive number."] $::Ermes::Wizard::window
            return 0
        }
        Ermes::Tree::Set Frequency $data(frequency) $data(frequency_units)
    }
    Ermes::Tree::Set Length_units $data(units)
    Ermes::Tree::Refresh
    return 1
}

################################# assignments #################################

# List of assignments, with a button to delete the selected ones
proc ::Ermes::Wizard::CreateList { f columns } {
    ttk::frame $f.list
    ttk::treeview $f.list.t -columns [dict keys $columns] -show headings -height 6 -yscrollcommand [list $f.list.s set]
    foreach {column title} $columns {
        $f.list.t heading $column -text $title -anchor w
        $f.list.t column $column -width 140
    }
    ttk::scrollbar $f.list.s -command [list $f.list.t yview]
    grid $f.list.t $f.list.s -sticky nsew
    grid columnconfigure $f.list 0 -weight 1
    grid rowconfigure $f.list 0 -weight 1
    bind $f.list.t <Delete> Ermes::Wizard::DeleteSelected
    ttk::button $f.delete -text [= "Delete"] -command Ermes::Wizard::DeleteSelected
    return $f.list
}

proc ::Ermes::Wizard::DeleteSelected {} {
    variable body
    variable rows
    foreach id [$body.content.list.t selection] {
        [dict get $rows $id] delete
    }
    Update
}

# After changing the assignments
proc ::Ermes::Wizard::Update {} {
    Ermes::Tree::Refresh
    ShowStep
}

# "3 volumes", or the number of the entity if it is only one
proc ::Ermes::Wizard::Describe { entities } {
    if { [llength $entities] == 1 } {
        return "# [lindex $entities 0]"
    }
    return [= "%s entities" [llength $entities]]
}

proc ::Ermes::Wizard::ShowMaterials { f } {
    variable data
    variable rows
    set total [llength [Volumes]]
    set free [llength [FreeVolumes]]
    if { !$total } {
        set text [= "The model has no volumes. Create or import the geometry first."]
    } elseif { $free } {
        set text [= "%s of %s volumes have no material yet." $free $total]
    } else {
        set text [= "All the volumes have a material."]
    }
    grid [Text $f.text $text] -columnspan 4 -sticky ew -pady {0 8}

    set names [split [Ermes::Tree::MaterialNames] ,]
    if { ![info exists data(material)] || $data(material) ni $names } {
        set data(material) [lindex $names 0]
    }
    ttk::label $f.lmaterial -text [= "Material"]
    ttk::combobox $f.material -values $names -textvariable ::Ermes::Wizard::data(material) -state readonly -width 18
    ttk::button $f.select -text [= "Select volumes..."] -command {
        Ermes::Wizard::AssignMaterial $::Ermes::Wizard::data(material) [Ermes::Wizard::Pick volume]
        Ermes::Wizard::Update
    }
    ttk::button $f.rest -text [= "Assign to the rest"] -command {
        Ermes::Wizard::AssignMaterial $::Ermes::Wizard::data(material) [Ermes::Wizard::FreeVolumes]
        Ermes::Wizard::Update
    }
    if { !$free } {
        $f.rest state disabled
    }
    grid $f.lmaterial $f.material $f.select $f.rest -sticky w -padx {0 8} -pady 4
    grid [CreateList $f [list material [= "Material"] entities [= "Volumes"]]] -columnspan 4 -sticky nsew -pady {8 4}
    set rows [dict create]
    foreach gNode [Ermes::Tree::ActiveGroups material_region] {
        dict set rows [$f.list.t insert {} end -values [list [Ermes::Tree::GetIn $gNode material] [Describe [GroupEntities $gNode]]]] $gNode
    }
    grid $f.delete -columnspan 4 -sticky w
    grid columnconfigure $f 3 -weight 1
    grid rowconfigure $f 2 -weight 1
}

proc ::Ermes::Wizard::LeaveMaterials {} {
    if { [llength [Volumes]] && [llength [FreeVolumes]] } {
        WarnWin [= "Some volumes have no material. Assign one to continue."] $::Ermes::Wizard::window
        return 0
    }
    return 1
}

proc ::Ermes::Wizard::ShowBoundaries { f } {
    variable data
    variable rows
    set case [CurrentCase]
    set items [dict get [Cases] $case items]
    set hints [dict create \
        waveguide [= "Add the ports first and then set the rest of the outer surfaces as metal walls."] \
        eddy [= "Add the coils or conductors with current. The outer surfaces are usually metal walls, far from the coils."] \
        electrostatic [= "Set at least one electrode. Surfaces without condition are insulated."]]
    grid [Text $f.text [dict get $hints $case]] -columnspan 4 -sticky ew -pady {0 8}

    if { ![info exists data(item)] || $data(item) ni $items } {
        set data(item) [lindex $items 0]
    }
    set titles [lmap name $items {dict get [Item $name] title}]
    ttk::label $f.litem -text [= "Add"]
    ttk::combobox $f.item -values $titles -state readonly -width 24
    $f.item current [lsearch $items $data(item)]
    bind $f.item <<ComboboxSelected>> [list apply {{items w} {
        set ::Ermes::Wizard::data(item) [lindex $items [$w current]]
        Ermes::Wizard::ShowStep
    }} $items $f.item]
    set item [Item $data(item)]
    set over [dict get $item over]
    ttk::button $f.select -text [dict get [list surface [= "Select surfaces..."] volume [= "Select volumes..."]] $over] \
        -command Ermes::Wizard::AddItem
    grid $f.litem $f.item $f.select -sticky w -padx {0 8} -pady 4
    if { "pec" in $items } {
        ttk::button $f.rest -text [= "Metal on the rest"] -command {
            Ermes::Wizard::AssignItem pec [Ermes::Wizard::FreeOuterSurfaces] {}
            Ermes::Wizard::Update
        }
        grid $f.rest -row 1 -column 3 -sticky w
    }
    ttk::frame $f.fields
    foreach {name label default} [dict get $item fields] {
        if { ![info exists data(field,$data(item),$name)] } {
            set data(field,$data(item),$name) $default
        }
        ttk::label $f.fields.l$name -text $label
        ttk::entry $f.fields.e$name -textvariable ::Ermes::Wizard::data(field,$data(item),$name) -width 16
        grid $f.fields.l$name $f.fields.e$name -sticky w -padx {0 8} -pady 2
    }
    grid $f.fields -column 1 -columnspan 3 -sticky w

    grid [CreateList $f [list kind [= "Condition"] entities [= "Assigned to"] values [= "Values"]]] -columnspan 4 -sticky nsew -pady {8 4}
    set rows [dict create]
    set done [list]
    foreach name $items {
        set item [Item $name]
        foreach gNode [Ermes::Tree::ActiveGroups [dict get $item condition]] {
            # two items can use the same condition, with different fixed values
            set matches 1
            foreach {field value} [dict get $item values] {
                set matches [expr {$matches && [Ermes::Tree::GetIn $gNode $field] eq $value}]
            }
            if { !$matches } continue
            set values [lmap {field label default} [dict get $item fields] {
                set node [$gNode selectNodes [format_xpath {./value[@n=%s]} $field]]
                string cat [get_domnode_attribute $node pn] " = " [$node @v]
            }]
            if { [dict get $item separate] } {
                set values [linsert $values 0 [= "Port %s" [Ermes::Tree::GetIn $gNode Port_ID]]]
            }
            dict set rows [$f.list.t insert {} end -values [list [dict get $item title] \
                [Describe [GroupEntities $gNode [dict get $item over]]] [join $values "; "]]] $gNode
        }
    }
    $f.list.t column values -width 220
    grid $f.delete -columnspan 4 -sticky w
    grid columnconfigure $f 3 -weight 1
    grid rowconfigure $f 3 -weight 1
}

proc ::Ermes::Wizard::AddItem {} {
    variable data
    variable window
    set item [Item $data(item)]
    set values [list]
    foreach {name label default} [dict get $item fields] {
        set value [string map {" " ""} $data(field,$data(item),$name)]
        set numbers [split $value ,]
        set valid [expr {[llength $numbers] == [llength [split $default ,]]}]
        foreach number $numbers {
            set valid [expr {$valid && [string is double -strict $number]}]
        }
        if { !$valid } {
            WarnWin [= "'%s' is not valid. Example: %s" $label $default] $window
            return
        }
        lappend values $name $value
    }
    AssignItem $data(item) [Pick [dict get $item over]] $values
    Update
}

################################ mesh and run ################################

proc ::Ermes::Wizard::ShowRun { f } {
    variable data
    set data(mesh_size) [SuggestedSize]
    if { [CurrentCase] eq "waveguide" } {
        set text [= "Suggested size: ten elements for each wavelength in the densest material. Use a smaller one around small details."]
    } else {
        set text [= "Suggested size: a coarse mesh to check the model. Assign smaller sizes to the coils and conductors in the Mesh menu."]
    }
    grid [Text $f.text $text] -columnspan 3 -sticky ew -pady {0 12}
    ttk::label $f.lsize -text [= "Element size (model units)"]
    ttk::entry $f.size -textvariable ::Ermes::Wizard::data(mesh_size) -width 10
    ttk::button $f.mesh -text [= "Generate mesh"] -command Ermes::Wizard::GenerateMesh
    grid $f.lsize $f.size $f.mesh -sticky w -padx {0 8} -pady 6
    set tetrahedra [GiD_Info Mesh NumElements Tetrahedra]
    ttk::label $f.lmesh -text [expr {$tetrahedra ? [= "Current mesh: %s tetrahedra" $tetrahedra] : [= "There is no mesh yet"]}]
    grid $f.lmesh -columnspan 3 -sticky w -pady {0 16}
    ttk::button $f.check -text [= "Check data"] -command Ermes::Gui::CheckData
    ttk::button $f.calculate -text [= "Calculate"] -command {GiD_Process Mescape Utilities Calculate}
    grid $f.check $f.calculate -sticky w -padx {0 8}
    if { !$tetrahedra } {
        $f.check state disabled
        $f.calculate state disabled
    }
    grid columnconfigure $f 2 -weight 1
}

proc ::Ermes::Wizard::GenerateMesh {} {
    variable data
    variable window
    if { ![string is double -strict $data(mesh_size)] || $data(mesh_size) <= 0 } {
        WarnWin [= "The element size must be a positive number."] $window
        return
    }
    set confirm [expr {[lindex [GiD_Info Mesh] 0] ? "Yes" : ""}]
    # keep the options of a model that was already meshed
    set last [GiD_Info Project LastElementSize]
    set from [expr {[string is double -strict $last] && $last > 0 ? "Model" : "Preferences"}]
    GiD_Process Mescape Meshing Generate {*}$confirm $data(mesh_size) MeshingParametersFrom=$from Mescape
    if { [winfo exists $window] } {
        ShowStep
    }
}
