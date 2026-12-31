# Checks the data before writing the input files of the solver

namespace eval ::Ermes::Validate {
    variable errors
}

proc ::Ermes::Validate::Error { message } {
    variable errors
    lappend errors $message
}

proc ::Ermes::Validate::Message { errors } {
    return "[= "The calculation can't start:"]\n\n- [join $errors "\n- "]"
}

# Returns the list of errors found
proc ::Ermes::Validate::Run {} {
    variable errors
    set errors [list]
    CheckMesh
    if { ![llength $errors] } {
        CheckVolumes
    }
    CheckGroups
    if { [Ermes::Tree::Get Problem_mode] ne "Electrostatic" } {
        CheckFrequency
        CheckFormulation
        CheckPorts
        CheckWaves
        CheckCurrents
    }
    if { [Ermes::Tree::Get Problem_mode] eq "Cold_plasma" } {
        CheckPlasma
    }
    CheckSolver
    CheckIntegrals
    return $errors
}

proc ::Ermes::Validate::CheckMesh {} {
    if { ![GiD_Info Mesh NumElements Tetrahedra] } {
        Error [= "There are no tetrahedra. Generate the mesh first."]
    }
    foreach type {Hexahedra Pyramid} {
        if { [GiD_Info Mesh NumElements $type] } {
            Error [= "ERMES does not support elements of type %s. Mesh the volumes with tetrahedra." $type]
        }
    }
}

# Every tetrahedron needs exactly one material
proc ::Ermes::Validate::CheckVolumes {} {
    set formats [dict create]
    set assigned 0
    foreach condition_name {material_region plasma_region} {
        foreach gNode [Ermes::Tree::ActiveGroups $condition_name] {
            set format [dict create [$gNode @n] "%d\n"]
            incr assigned [GiD_WriteCalculationFile elements -count -elemtype Tetrahedra -elements_faces elements $format]
            set formats [dict merge $formats $format]
        }
    }
    set unique 0
    if { [dict size $formats] } {
        set unique [GiD_WriteCalculationFile elements -count -unique -elemtype Tetrahedra -elements_faces elements $formats]
    }
    set total [GiD_Info Mesh NumElements Tetrahedra]
    if { $unique < $total } {
        Error [= "%s of %s tetrahedra have no material. Assign one in 'Volumes'." [expr {$total-$unique}] $total]
    }
    if { $assigned > $unique } {
        Error [= "Some volumes have more than one material. Check 'Volumes'."]
    }
}

# The groups must have mesh entities of the kind that the condition needs
proc ::Ermes::Validate::CheckGroups {} {
    foreach condition [[Ermes::Tree::Root] selectNodes {//condition}] {
        foreach gNode [Ermes::Tree::ActiveGroups [$condition @n]] {
            set group [$gNode @n]
            set label [= [$condition @pn]]
            if { ![GiD_Groups exists $group] } {
                Error [= "%s: the group '%s' does not exist." $label $group]
                continue
            }
            set format [dict create $group "%d\n"]
            switch [$condition @ovm] {
                element {
                    set count [GiD_WriteCalculationFile elements -count -elemtype Tetrahedra -elements_faces elements $format]
                }
                face_element {
                    set count [GiD_WriteCalculationFile elements -count -elemtype Tetrahedra -elements_faces faces $format]
                }
                default {
                    set count [GiD_WriteCalculationFile nodes -count $format]
                    if { [GiD_EntitiesGroups get $group volumes -count] } {
                        Error [= "%s: the group '%s' has volumes. Use a group with only points, lines or surfaces." $label $group]
                    }
                }
            }
            if { !$count && [GiD_Info Mesh NumElements Tetrahedra] } {
                Error [= "%s: the group '%s' has no mesh. Is it empty, or was the mesh generated before assigning it?" $label $group]
            }
        }
    }
}

proc ::Ermes::Validate::CheckFrequency {} {
    switch [Ermes::Tree::Get Frequency_mode] {
        single {
            if { [Ermes::Tree::Get Frequency] <= 0 } {
                Error [= "The frequency must be positive."]
            }
        }
        sweep {
            lassign [lmap n {Initial_frequency Final_frequency Step_frequency} {Ermes::Tree::Get $n}] from to step
            if { $from <= 0 || $to < $from || $step <= 0 } {
                Error [= "Frequency sweep: 'From' and 'Step' must be positive, and 'To' not lower than 'From'."]
            }
            if { [Ermes::Tree::Get Solving_mode] eq "Read_X" } {
                Error [= "Frequency sweep: 'Reuse saved solution' only works with one frequency."]
            }
        }
        complex {
            if { [Ermes::Tree::Get Problem_mode] eq "Cold_plasma" } {
                Error [= "A complex frequency can't be used with cold plasma."]
            }
            if { [Ermes::Tree::Get Real_s] == 0 && [Ermes::Tree::Get Imag_s] == 0 } {
                Error [= "The complex frequency can't be zero."]
            }
            foreach condition_name {Port_TE10 Port_TEM Plane_wave Gaussian_beam Far_field} {
                if { [llength [Ermes::Tree::ActiveGroups $condition_name]] } {
                    Error [= "Complex frequency: ports, waves and open boundaries are not available."]
                    break
                }
            }
        }
    }
}

proc ::Ermes::Validate::CheckFormulation {} {
    # a complex frequency always uses potentials
    if { [llength [Ermes::Tree::ActiveGroups Voltage_Full_wave]] && [Ermes::Tree::Get Potentials] eq "Off"
         && [Ermes::Tree::Get Frequency_mode] ne "complex" } {
        Error [= "The voltages need the potentials A-V as unknowns. Change it in 'Formulation'."]
    }
}

proc ::Ermes::Validate::CheckPorts {} {
    set used [dict create]
    foreach {condition_name geometry_proc} {
        Port_TE10 Ermes::Ports::TE10
        Port_TEM  Ermes::Ports::TEM
    } {
        foreach gNode [Ermes::Tree::ActiveGroups $condition_name] {
            set group [$gNode @n]
            set id [Ermes::Tree::GetIn $gNode Port_ID]
            if { [dict exists $used $id] } {
                Error [= "Ports '%s' and '%s' have the same number (%s)." [dict get $used $id] $group $id]
            }
            dict set used $id $group
            if { [catch { $geometry_proc $gNode } geometry] } {
                Error [= "Port '%s': %s. Type its geometry by hand or check the group." $group $geometry]
                continue
            }
            if { $condition_name eq "Port_TE10" } {
                lassign $geometry origin height width
                set size [Ermes::Ports::Norm [Ermes::Ports::Cross \
                    [Ermes::Ports::Sub $height $origin] [Ermes::Ports::Sub $width $origin]]]
                if { $size == 0 } {
                    Error [= "Port '%s': the corners do not define a rectangle." $group]
                }
            } else {
                lassign $geometry centre inner outer
                if { $inner <= 0 || $outer <= $inner } {
                    Error [= "Port '%s': the outer diameter must be larger than the inner one, and both positive." $group]
                }
            }
        }
    }
}

# polarization and propagation can't be zero and must be perpendicular
proc ::Ermes::Validate::CheckDirections { label node polarization_name propagation_name } {
    set polarization [Ermes::Write::VectorIn $node $polarization_name]
    set propagation [Ermes::Write::VectorIn $node $propagation_name]
    set a [Ermes::Ports::Norm $polarization]
    set b [Ermes::Ports::Norm $propagation]
    if { $a == 0 || $b == 0 } {
        Error [= "%s: polarization and propagation can't be zero." $label]
    } elseif { abs([Ermes::Ports::Dot $polarization $propagation]) > 1e-3*$a*$b } {
        Error [= "%s: polarization and propagation must be perpendicular." $label]
    }
}

proc ::Ermes::Validate::CheckWaves {} {
    foreach gNode [Ermes::Tree::ActiveGroups Plane_wave] {
        # without field it is an impedance condition, and the directions do not matter
        if { [Ermes::Tree::GetIn $gNode Module_E_field] != 0 } {
            CheckDirections [= "Plane wave '%s'" [$gNode @n]] $gNode Polarization Wave_vector
        }
    }
    foreach node [[Ermes::Tree::Root] selectNodes {//blockdata[@n='extra_wave']}] {
        if { [Ermes::Tree::GetIn $node Enabled] } {
            CheckDirections [= "Extra plane wave '%s'" [$node @name]] $node Polarization Wave_vector
        }
    }
    foreach gNode [Ermes::Tree::ActiveGroups Gaussian_beam] {
        set label [= "Gaussian beam '%s'" [$gNode @n]]
        CheckDirections $label $gNode GB_polarization GB_wave_vector
        foreach name {GB_radius_par GB_radius_per} {
            if { [Ermes::Tree::GetIn $gNode $name] <= 0 } {
                Error [= "%s: the waist radius must be positive." $label]
                break
            }
        }
    }
}

proc ::Ermes::Validate::CheckCurrents {} {
    foreach gNode [Ermes::Tree::ActiveGroups Current_density] {
        if { [Ermes::Tree::GetIn $gNode J_type] ne "cartesian"
             && [Ermes::Ports::Norm [Ermes::Write::VectorIn $gNode J_axis]] == 0 } {
            Error [= "Current density '%s': the axis can't be zero." [$gNode @n]]
        }
    }
}

proc ::Ermes::Validate::CheckPlasma {} {
    if { ![llength [Ermes::Tree::ActiveGroups plasma_region]] } {
        Error [= "Assign the volumes with plasma in 'Volumes > Cold plasma region'."]
    }
    if { [Ermes::Tree::Get Geometry_extrapolation] in {Flat_1D Curved}
         && [Ermes::Ports::Norm [Ermes::Tree::Vector [Ermes::Tree::Get TK_axis]]] == 0 } {
        Error [= "Cold plasma: the tokamak axis can't be zero."]
    }
    set files [list [Ermes::Tree::Get ne_file_path] [Ermes::Tree::Get Be_file_path]]
    if { [Ermes::Tree::Get Geometry_extrapolation] eq "Tensor" } {
        lappend files Tensor_K_CPGE.bin
    }
    set directory [Ermes::ProjectDirectory]
    foreach name $files {
        if { [regexp {\s} $name] || $name eq "" } {
            Error [= "Cold plasma: the file path '%s' can't be empty or have spaces." $name]
        } elseif { $directory ne "" && ![file exists [file join $directory $name]] } {
            Error [= "Cold plasma: the file '%s' does not exist in the project folder." $name]
        }
    }
    if { [Ermes::Tree::Get E_par_tolerance] ne "Off" && [llength [Ermes::Tree::ActiveGroups PMC]]
         && ![string match "EDG_*" [Ermes::Tree::Get Element_type]] } {
        Error [= "Cold plasma: 'Cancel parallel E' is not compatible with PMC surfaces."]
    }
}

proc ::Ermes::Validate::CheckSolver {} {
    foreach {name label} [list Max_iterations [= "Maximum iterations"] Iteration_step [= "Report every"]] {
        if { [Ermes::Tree::Get $name] < 1 } {
            Error [= "Solver: '%s' must be positive." $label]
        }
    }
    set tolerance [Ermes::Tree::Get Tolerance]
    if { $tolerance <= 0 || $tolerance >= 1 } {
        Error [= "Solver: the tolerance must be between 0 and 1."]
    }
    if { [Ermes::Tree::LengthFactor] <= 0 } {
        Error [= "The metres per model unit must be positive."]
    }
}

proc ::Ermes::Validate::CheckIntegrals {} {
    foreach {condition_name field} {Surface_integral Surface_ID Volume_integral Volume_ID} {
        foreach gNode [Ermes::Tree::ActiveGroups $condition_name] {
            if { [Ermes::Tree::GetIn $gNode $field] < 1 } {
                Error [= "The integral id of group '%s' must be positive." [$gNode @n]]
            }
        }
    }
}
