# Files 1 to 10 and 19: nodes and elements

proc ::Ermes::Write::Nodes {} {
    Line "// List of nodes (Ids and XYZ coordinates)"
    GiD_WriteCalculationFile coordinates -factor [Ermes::Tree::LengthFactor] "No\[%d\] = p(%.18f,%.18f,%.18f);\n"
}

# Writes one line for each node of a condition. A node can only have one value: the ones over
# surfaces win over the ones over lines, and these over the ones over points (as the classic
# problemtype does).
# make_text: command prefix, returns the text after No[id] for a group
proc ::Ermes::Write::NodeValues { condition_name make_text } {
    set text_by_node [dict create]
    set groups [Ermes::Tree::ActiveGroups $condition_name]
    foreach ov {surface line point} {
        foreach gNode $groups {
            if { [$gNode @ov ""] ne $ov } continue
            set text [{*}$make_text $gNode]
            foreach node [GiD_WriteCalculationFile nodes -return [dict create [$gNode @n] "%d\n"]] {
                if { ![dict exists $text_by_node $node] } {
                    dict set text_by_node $node $text
                }
            }
        }
    }
    foreach node [lsort -integer [dict keys $text_by_node]] {
        Line "No\[$node\][dict get $text_by_node $node]"
    }
}

proc ::Ermes::Write::Voltages {} {
    Line "// Voltages applied on nodes"
    NodeValues Voltage_Electrostatic {apply {{gNode} {
        return ".V.Fix([Ermes::Write::Num [Ermes::Tree::GetIn $gNode Voltage]]);"
    }}}
    NodeValues Voltage_Full_wave {apply {{gNode} {
        set values [lmap n {Module_Voltage Phase_Voltage} {Ermes::Tree::GetIn $gNode $n}]
        return ".V.FixC(\[[Ermes::Write::Nums $values]\]);"
    }}}
}

proc ::Ermes::Write::SingularNodes {} {
    Line "// List of singular nodes (ungaged layers formulation)"
    NodeValues Singularity {apply {{gNode} {
        return ".Sg.Fix([Ermes::Tree::GetIn $gNode Ungaged_layers]);"
    }}}
}

proc ::Ermes::Write::VolumeElements {} {
    Line "// Volumetric elements"
    set formats [dict create]
    foreach gNode [Ermes::Tree::ActiveGroups material_region] {
        dict set formats [$gNode @n] "VE(%d,%d,%d,%d,[MaterialId [Ermes::Tree::GetIn $gNode material]]);"
    }
    foreach gNode [Ermes::Tree::ActiveGroups plasma_region] {
        dict set formats [$gNode @n] "VE(%d,%d,%d,%d,[PlasmaId]);"
    }
    Tetrahedra $formats
}

proc ::Ermes::Write::CurrentElements {} {
    Line "// Volumetric J source elements"
    Tetrahedra [GroupFormats Current_density JE 4 CurrentProperty]
}

proc ::Ermes::Write::DirichletElements {} {
    foreach {condition_name title} {
        PEC "Perfect Electric Conductor (PEC) surface elements"
        PMC "Perfect Magnetic Conductor (PMC) surface elements"
        TEC "Transversal ElectriC field (TEC) surface elements"
    } {
        Line "// $title"
        set formats [dict create]
        foreach gNode [Ermes::Tree::ActiveGroups $condition_name] {
            dict set formats [$gNode @n] "$condition_name = n(\[%d,%d,%d\]);"
        }
        Faces $formats
        Line
    }
}

proc ::Ermes::Write::RobinElements {} {
    Line "// Far-field elements"
    set formats [dict create]
    foreach gNode [Ermes::Tree::ActiveGroups Far_field] {
        dict set formats [$gNode @n] "FF(%d,%d,%d);"
    }
    Faces $formats
    foreach {title condition_name command make_property} {
        "Cold plasma far-field elements"        Far_field_plasma   PFF PlasmaWaveProperty
        "Electrostatic Robin elements"          Flux_electrostatic GRC ElectrostaticFluxProperty
        "Quasi-static Robin elements"           Flux_quasistatic   GRC QuasistaticFluxProperty
        "Plane wave elements"                   Plane_wave         GRC PlaneWaveProperty
        "Gaussian beam elements"                Gaussian_beam      GRC GaussianBeamProperty
    } {
        Line
        Line "// $title"
        Faces [GroupFormats $condition_name $command 3 $make_property]
    }
    PortElements excite RWP COP
}

# Ports used as boundary condition (use = excite) or to compute S-parameters (use = measure)
proc ::Ermes::Write::PortElements { use rectangular coaxial } {
    foreach {title condition_name command make_property} [list \
        "Rectangular waveguide port elements (TE10 mode)" Port_TE10 $rectangular RectangularPortProperty \
        "Coaxial waveguide port elements (TEM mode)"      Port_TEM  $coaxial     CoaxialPortProperty] {
        Line
        Line "// $title"
        set formats [dict create]
        foreach gNode [Ermes::Tree::ActiveGroups $condition_name] {
            if { $use in [split [Ermes::Tree::GetIn $gNode Port_use] _] } {
                dict set formats [$gNode @n] "$command\(%d,%d,%d,[GroupId $gNode $make_property]);"
            }
        }
        Faces $formats
    }
}

proc ::Ermes::Write::PeriodicElements {} {
    Line "// Periodic boundary condition elements"
    set groups [Ermes::Tree::ActiveGroups Periodic]
    if { ![llength $groups] } {
        return
    }
    # the solver needs the material of the tetrahedron of each face
    set id_by_tetrahedron [dict create]
    foreach {condition_name id_command} {
        material_region {MaterialId [Ermes::Tree::GetIn $region material]}
        plasma_region   {PlasmaId}
    } {
        foreach region [Ermes::Tree::ActiveGroups $condition_name] {
            set id [eval $id_command]
            foreach tetrahedron [GiD_EntitiesGroups get [$region @n] elements -element_type tetrahedra] {
                dict set id_by_tetrahedron $tetrahedron $id
            }
        }
    }
    foreach gNode $groups {
        set id [GroupId $gNode PeriodicProperty]
        foreach face [GroupFaces [$gNode @n]] {
            lassign $face a b c tetrahedron
            Line "PBC($a,$b,$c,[dict get $id_by_tetrahedron $tetrahedron],$id);"
        }
    }
}

proc ::Ermes::Write::ContactElements {} {
    Line "// Contact elements (discontinuity surfaces)"
    if { [Ermes::Tree::Get Problem_mode] ne "Electrostatic" && [Ermes::Tree::Get Contact_detect] eq "Manual" } {
        GiD_WriteCalculationFile all_connectivities -elemtype Prism "%.0sCE = n(\[%d,%d,%d,%d,%d,%d\]);\n"
    }
}

proc ::Ermes::Write::IntegralElements {} {
    if { [Ermes::Tree::Get Problem_mode] eq "Electrostatic" && [Ermes::Tree::Get Results_mode] ne "Nodes" } {
        Line "// Tetrahedra of the surfaces to integrate, for the integrals of non-smoothed fields"
        foreach gNode [Ermes::Tree::ActiveGroups Surface_integral] {
            foreach face [GroupFaces [$gNode @n]] {
                Line "PVIE([join [TetrahedronNodes [lindex $face 3]] ,],0);"
            }
        }
        Line
        Line "// Initiate non-smooth integration surface counter"
        Command Ini_Surf_Counter
    }
    PortElements measure PRWP PCOP
    Line
    Line "// Fields integration over a surface"
    Faces [GroupFormats Surface_integral PSIE 3 SurfaceIntegralProperty]
    Line
    Line "// Fields integration over a volume"
    Tetrahedra [GroupFormats Volume_integral PVIE 4 VolumeIntegralProperty]
}

proc ::Ermes::Write::ImportedRobinElements {} {
    set formats [dict create]
    foreach gNode [Ermes::Tree::ActiveGroups Imported_Robin] {
        dict set formats [$gNode @n] "%d %d %d [Ermes::Tree::GetIn $gNode IRBCS_ID]"
    }
    Faces $formats
}
