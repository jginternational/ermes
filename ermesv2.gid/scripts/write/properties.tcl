# Files 11 to 13: PROPERTIES[id], cold plasma and multiple plane waves
#
# The solver uses PROPERTIES[id] for the materials and also for the data of ports, waves,
# sources, etc. The meaning of the four vectors depends on the kind of element that uses them.

proc ::Ermes::Write::AddProperty { title assignments } {
    variable properties
    lappend properties [list $title $assignments]
    return [llength $properties]
}

# ibc, ibc2: 2 values. flow, current: 6 values
proc ::Ermes::Write::AddVectors { title ibc {ibc2 {0 0}} {flow {0 0 0 0 0 0}} {current {0 0 0 0 0 0}} } {
    return [AddProperty $title [list \
        COMPLEX_IBC                "\[[Nums $ibc]\]" \
        COMPLEX_IBC_2o             "\[[Nums $ibc2]\]" \
        COMPLEX_NEUMANN_FLOW       "\[[Nums $flow]\]" \
        SINUSOIDAL_SURFACE_CURRENT "\[[Nums $current]\]"]]
}

# Id of the data of a <group>, registered only once
proc ::Ermes::Write::GroupId { gNode make_property } {
    variable group_ids
    if { ![dict exists $group_ids $gNode] } {
        dict set group_ids $gNode [$make_property $gNode]
    }
    return [dict get $group_ids $gNode]
}

# Values of a <group> in SI units
proc ::Ermes::Write::In { gNode args } {
    return [lmap name $args {Ermes::Tree::GetIn $gNode $name}]
}

proc ::Ermes::Write::VectorIn { gNode name } {
    return [Ermes::Tree::Vector [Ermes::Tree::GetIn $gNode $name]]
}

proc ::Ermes::Write::PointIn { gNode name } {
    return [Scale [VectorIn $gNode $name]]
}

################################# materials #################################

proc ::Ermes::Write::AddMaterial { title conductivity conductivity_img permittivity permittivity_img permeability permeability_img } {
    return [AddProperty $title [list \
        REAL_ELECTRIC_CONDUCTIVITY [Num $conductivity] \
        IMAG_ELECTRIC_CONDUCTIVITY [Num $conductivity_img] \
        REAL_ELECTRIC_PERMITTIVITY [Num $permittivity] \
        IMAG_ELECTRIC_PERMITTIVITY [Num $permittivity_img] \
        REAL_MAGNETIC_PERMEABILITY [Num $permeability] \
        IMAG_MAGNETIC_PERMEABILITY [Num $permeability_img]]]
}

proc ::Ermes::Write::MaterialId { name } {
    variable material_ids
    if { ![dict exists $material_ids $name] } {
        foreach node [Ermes::Tree::MaterialNodes] {
            if { [$node @name] eq $name } {
                dict set material_ids $name [AddMaterial $name {*}[In $node \
                    Electric_conductivity_real Electric_conductivity_img \
                    Electric_permittivity_real Electric_permittivity_img \
                    Magnetic_permeability_real Magnetic_permeability_img]]
            }
        }
    }
    return [dict get $material_ids $name]
}

proc ::Ermes::Write::PlasmaId {} {
    variable material_ids
    # the key can't be the name of a material
    set key ","
    if { ![dict exists $material_ids $key] } {
        dict set material_ids $key [AddMaterial "Cold plasma background material" 0 0 1 0 1 0]
    }
    return [dict get $material_ids $key]
}

################################### ports ###################################

proc ::Ermes::Write::RectangularPortProperty { gNode } {
    lassign [Ermes::Ports::TE10 $gNode] origin height width
    return [AddVectors "Rectangular waveguide port" \
        [concat [In $gNode Port_ID] 0] \
        [In $gNode Mod_Ein Phas_Ein] \
        [concat [Scale $origin] 0 0 0] \
        [concat [Scale $height] [Scale $width]]]
}

proc ::Ermes::Write::CoaxialPortProperty { gNode } {
    lassign [Ermes::Ports::TEM $gNode] centre inner_diameter outer_diameter
    return [AddVectors "Coaxial waveguide port" \
        [concat [In $gNode Port_ID] 0] \
        [In $gNode Mod_Ein Phas_Ein] \
        [concat [Scale $centre] [Scale [list $inner_diameter $outer_diameter]] 0] \
        [concat [In $gNode Epr_coax Mu_coax] 0 0 0 0]]
}

############################# waves and currents #############################

proc ::Ermes::Write::PlaneWaveProperty { gNode } {
    set kind [expr {[Ermes::Tree::GetIn $gNode Multiple_waves] ? 2 : 1}]
    return [AddVectors "Plane wave" \
        [In $gNode IBC_conductivity_real IBC_conductivity_img] \
        [In $gNode IBC_permittivity_real IBC_permittivity_img] \
        [concat [In $gNode IBC_permeability_real IBC_permeability_img] 0 [In $gNode Module_E_field Phase_E_field] $kind] \
        [concat [VectorIn $gNode Polarization] [VectorIn $gNode Wave_vector]]]
}

proc ::Ermes::Write::GaussianBeamProperty { gNode } {
    set kind [dict get {Standard 3 Matched 4} [Ermes::Tree::GetIn $gNode GB_port_match]]
    return [AddVectors "Gaussian beam" \
        [In $gNode GB_module_E_per GB_phase_E_per] \
        [Scale [In $gNode GB_radius_par GB_radius_per]] \
        [concat [PointIn $gNode GB_origin] [In $gNode GB_module_E_par GB_phase_E_par] $kind] \
        [concat [VectorIn $gNode GB_polarization] [VectorIn $gNode GB_wave_vector]]]
}

proc ::Ermes::Write::QuasistaticFluxProperty { gNode } {
    return [AddVectors "Quasi-static Robin coefficients" \
        [In $gNode Robin_coeff_real Robin_coeff_img] [In $gNode Module_Flux Phase_Flux]]
}

proc ::Ermes::Write::ElectrostaticFluxProperty { gNode } {
    return [AddVectors "Electrostatic Robin coefficients" \
        [concat [In $gNode Robin_coeff] 0] [concat [In $gNode Flux] 0]]
}

proc ::Ermes::Write::CurrentProperty { gNode } {
    set type [Ermes::Tree::GetIn $gNode J_type]
    set title "Current density: $type"
    set cartesian [In $gNode Jx Phx Jy Phy Jz Phz]
    set around_axis [In $gNode Ja Pha]
    set axis [concat [PointIn $gNode J_origin] [VectorIn $gNode J_axis]]
    set torus [In $gNode Jpol Php Jtor Pht]
    set radius [concat [Scale [In $gNode J_R]] 0]
    switch $type {
        cartesian    { return [AddVectors $title {0 0} {0 0} {0 0 0 0 0 0} $cartesian] }
        axisymmetric { return [AddVectors $title $around_axis {0 0} $axis] }
        combined     { return [AddVectors $title $around_axis {0 0} $axis $cartesian] }
        helicoidal   { return [AddVectors $title {0 0} $radius $axis [concat $torus 0 0]] }
        plasma_mode  { return [AddVectors $title {0 0} $radius $axis [concat $torus [In $gNode PM_M] 1]] }
    }
    error "unknown current density type '$type'"
}

################################# only an id #################################

proc ::Ermes::Write::AddId { title id {value 0} } {
    return [AddProperty $title [list COMPLEX_IBC "\[$id,[Num $value]\]"]]
}

proc ::Ermes::Write::PlasmaWaveProperty { gNode } {
    set type [Ermes::Tree::GetIn $gNode Plasma_wave_type]
    return [AddId "Plasma wave $type" [dict get {FW 1 RW 2 LW 3 PW 4} $type]]
}

proc ::Ermes::Write::PeriodicProperty { gNode } {
    set face [Ermes::Tree::GetIn $gNode Face]
    lassign [dict get {
        Front {11 PBC_FB_pha_dif} Back {12 PBC_FB_pha_dif}
        Right {21 PBC_RL_pha_dif} Left {22 PBC_RL_pha_dif}
    } $face] id phase
    return [AddId "Periodic surface: $face" $id [Ermes::Tree::Get $phase]]
}

proc ::Ermes::Write::SurfaceIntegralProperty { gNode } {
    return [AddId "Surface to integrate" [Ermes::Tree::GetIn $gNode Surface_ID]]
}

proc ::Ermes::Write::VolumeIntegralProperty { gNode } {
    return [AddId "Volume to integrate" [Ermes::Tree::GetIn $gNode Volume_ID]]
}

################################### files ###################################

proc ::Ermes::Write::Properties {} {
    variable properties
    set id 0
    foreach item $properties {
        incr id
        lassign $item title assignments
        Line "// [string map {\n " "} $title]"
        foreach {variable_name value} $assignments {
            Line "PROPERTIES\[$id\].$variable_name = $value;"
        }
        Line
    }
}

# This file is read as a sequence of values, without names
proc ::Ermes::Write::Plasma {} {
    if { ![llength [Ermes::Tree::ActiveGroups plasma_region]] } {
        return
    }
    Line [PlasmaId]
    Line [dict get {Flat_1D 0 Curved 1 Full_3D 2 Tensor 3} [Ermes::Tree::Get Geometry_extrapolation]]
    foreach name {Poloidal_ne_curvature Poloidal_Be_curvature} {
        Line [Num [Scale [Ermes::Tree::Get $name]]]
    }
    foreach name {L1_origin TK_origin} {
        Line [lmap value [Scale [Ermes::Tree::Vector [Ermes::Tree::Get $name]]] {Num $value}]
    }
    Line [lmap value [Ermes::Tree::Vector [Ermes::Tree::Get TK_axis]] {Num $value}]
    Line [Ermes::Tree::Get ne_file_path]
    Line [Ermes::Tree::Get Be_file_path]
    foreach species {H1_1 H2_1 H3_1 He3_1 He3_2 He4_1 He4_2 Be9_1 Be9_2 Be9_3 Be9_4 Ne20_10 Ni60_20 W184_25} {
        Line [Ermes::Tree::Get $species]
    }
    Line [dict get {Full_matrix 0 Herm-Full 1 Herm-Symm 2} [Ermes::Tree::Get Matrix_format]]
    foreach {name custom} {Kij_tolerance custom_Kij_tol E_par_tolerance custom_E_par_tol} {
        Line [string map {Off 0.0} [GetCustom $name $custom]]
    }
    Line [dict get {
        No_damping 0 Background_ctc 1 Background_den 2 ComplexFreq_all 3 ComplexFreq_ele 4
    } [Ermes::Tree::Get Damping_mode]]
    Line [Ermes::Tree::Get Damping_value]
}

proc ::Ermes::Write::GetCustom { name custom_name } {
    set value [Ermes::Tree::Get $name]
    if { $value eq "custom" } {
        return [Ermes::Tree::Get $custom_name]
    }
    return $value
}

# Waves added to the surfaces with Multiple_waves
proc ::Ermes::Write::PlaneWaves {} {
    set waves [list]
    foreach gNode [Ermes::Tree::ActiveGroups Plane_wave] {
        if { [Ermes::Tree::GetIn $gNode Multiple_waves] } {
            lappend waves $gNode
        }
    }
    if { ![llength $waves] } {
        return
    }
    foreach node [[Ermes::Tree::Root] selectNodes {//blockdata[@n='extra_wave']}] {
        if { [Ermes::Tree::GetIn $node Enabled] } {
            lappend waves $node
        }
    }
    # the same wave can be assigned to several groups, but it must be added only once
    set lines [lmap node $waves {
        lmap value [concat [In $node Module_E_field Phase_E_field] [VectorIn $node Polarization] \
            [VectorIn $node Wave_vector]] {Num $value}
    }]
    foreach line [lsort -unique $lines] {
        Line $line
    }
}
