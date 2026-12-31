# Writes the same cases with the classic problemtype and with ermesv2, on the same mesh.
# Run by compare.py, that sets the environment variables used here.

set out $env(ERMES_TEST_OUT)
set log [open $out/log.txt w]
proc Log { text } {
    puts $::log $text
    flush $::log
}

################################# geometry #################################

# Two boxes that share the face x=3 (sizes 3x2x1 and 2x2x1) and a coaxial line
proc CreateGeometry {} {
    GiD_Process Mescape Geometry Create Object Rectangle 0,0,0 3,2,0 escape
    Extrude 1 0,0,1
    Extrude [Surface 3 1 0.5] 2,0,0
    GiD_Process Mescape Geometry Create Object CirclePNR 10 1 0 0 0 1 0.4 escape escape
    GiD_Process Mescape Geometry Create Object CirclePNR 10 1 0 0 0 1 1.0 escape escape
    set circles [lrange [GiD_Geometry list surface] end-1 end]
    set lines [lrange [GiD_Geometry list line] end-1 end]
    GiD_Process Mescape Geometry Delete Surfaces {*}$circles escape
    GiD_Process Mescape Geometry Create NurbsSurface {*}$lines escape escape
    set ::ring [lindex [GiD_Geometry list surface] end]
    Extrude $::ring 0,0,1.5
}

proc Extrude { surface vector } {
    GiD_Process Mescape Utilities Copy Surfaces Duplicate DoExtrude Volumes MaintainLayers \
        Translation FNoJoin 0,0,0 FNoJoin $vector $surface Mescape
}

# Plane surface with this centre
proc Surface { x y z } {
    foreach id [GiD_Geometry list surface] {
        lassign [GiD_Geometry get surface $id label_position] a b c
        if { abs($a-$x)+abs($b-$y)+abs($c-$z) < 1e-6 } {
            return $id
        }
    }
    error "surface $x $y $z not found"
}

proc CreateGroups {} {
    foreach {type prefix} {point P line L surface S volume V} {
        foreach id [GiD_Geometry list $type] {
            GiD_Groups create $prefix$id
            GiD_EntitiesGroups assign $prefix$id ${type}s $id
        }
    }
}

proc GenerateMesh {} {
    GiD_Process Mescape Meshing Generate {*}[expr {[lindex [GiD_Info Mesh] 0] ? "Yes" : ""}] 0.45 MeshingParametersFrom=Preferences Mescape
    # a contact element: its shape does not matter to compare files
    GiD_Mesh create element append Prism 6 {1 2 3 4 5 6}
}

############################### problemtypes ###############################

proc Load { path } {
    GiD_Process Mescape Data Defaults ProblemType Yes [file rootname $path] escape
}

# classic: general data {question value ...}
proc G { args } {
    foreach {name value} $args {
        GiD_AccessValue set gendata $name $value
    }
}
# classic: data of a material
proc M { material args } {
    foreach {name value} $args {
        GiD_AccessValue set materials $material $name $value
    }
}
# classic: condition over entities
proc C { condition over ids args } {
    GiD_AssignData condition $condition $over $args $ids
}
# new: values of the tree
proc T { args } {
    foreach {name value} $args {
        Ermes::Tree::Set $name {*}$value
    }
}
# new: assign a group. The type of entity is the prefix of the group
proc A { condition group args } {
    set ov [dict get {P point L line S surface V volume} [string index $group 0]]
    Ermes::Tree::Assign $condition $group $ov $args
}

proc Material { name args } {
    foreach node [Ermes::Tree::MaterialNodes] {
        if { [$node @name] eq $name } {
            foreach {field value} $args {
                Ermes::Tree::SetNode [$node selectNodes [format_xpath {./value[@n=%s]} $field]] $value
            }
        }
    }
}

proc Run { name classic new } {
    global env out
    foreach {kind path script} [list classic $env(ERMES_CLASSIC) $classic new $env(ERMES_NEW) $new] {
        set files [glob -nocomplain $out/model.gid/model*.dat]
        file delete {*}$files
        set code [catch {
            Load $path
            # errors of the problemtype
            proc WarnWin { text args } { Log "WARNING $text" }
            uplevel #0 $script
            if { $kind eq "classic" } {
                # the classic conditions are copied to the mesh only when it is generated
                GenerateMesh
            }
            GiD_Process Mescape Files WriteCalcFile
        } message]
        if { $code } {
            Log "ERROR $name $kind: $::errorInfo"
        } elseif { ![file exists $out/model.gid/model.dat] } {
            Log "ERROR $name $kind: nothing written"
        } else {
            foreach file [glob $out/model.gid/model*.dat] {
                file rename $file $out/$name-$kind[string range [file tail $file] 5 end]
            }
            Log "written $name $kind"
        }
    }
}

################################### cases ###################################

CreateGeometry
CreateGroups
lassign [GiD_Geometry list volume] v1 v2 v3
set in     [Surface 0 1 0.5]
set out2   [Surface 5 1 0.5]
set inner  [Surface 3 1 0.5]
set side1  [Surface 1.5 0 0.5]
set side2  [Surface 1.5 2 0.5]
set side3  [Surface 4 0 0.5]
set side4  [Surface 4 2 0.5]
set bottom1 [Surface 1.5 1 0]
set top1    [Surface 1.5 1 1]
set bottom2 [Surface 4 1 0]
set top2    [Surface 4 1 1]
GenerateMesh
GiD_Process Mescape Files SaveAs $out/model.gid Mescape

set classic_materials {
    GiD_AssignData material Vacuum volumes "$v1 $v3"
    GiD_AssignData material Dielectric volumes $v2
    M Dielectric Electric_conductivity_real 0.02 Electric_conductivity_img 0.001 Electric_permittivity_real 3.5 \
        Electric_permittivity_img 0.1 Magnetic_permeability_real 1.2 Magnetic_permeability_img 0.03
}
set new_materials {
    A material_region V$v1 material Vacuum
    A material_region V$v3 material Vacuum
    A material_region V$v2 material Dielectric
    Material Dielectric Electric_conductivity_real 0.02 Electric_conductivity_img 0.001 Electric_permittivity_real 3.5 \
        Electric_permittivity_img 0.1 Magnetic_permeability_real 1.2 Magnetic_permeability_img 0.03
}

# Ports: the geometry is computed by ermesv2 and typed in the classic one
Run ports {
    eval $classic_materials
    G Length_units cm Symmetry 3D Frequency 9.5e9 Poynting_vector 1 Joule_heating 1 Lorentz_force 1 E(t) 1 B(t) 1 \
        Power_balance 1 Solver Direct_solver
    M RWPort_1 Mod_RW_Ein 1.5 Phas_RW_Ein 0.5 Height_Z 1 Width_Y 2
    M RWPort_2 RW_00_X 5 Height_X 5 Height_Z 1 Width_X 5 Width_Y 2
    M CoaxialPort_1 CC_Port_ID 3 Phas_CC_Ein 0.25 CC_00_X 10 CC_00_Y 1 Inner_D 0.8 Exter_D 2 Epr_coax 2.1 Mu_coax 1.1
    C RW_port_TE10_condition surfaces $in RWPort_1
    C RW_port_TE10_condition surfaces $out2 RWPort_2
    C Projection_RWTE10 surfaces $in RWPort_1
    C Projection_RWTE10 surfaces $out2 RWPort_2
    C Coaxial_TEM_condition surfaces $ring CoaxialPort_1
    C Perfect_Electric_Conductor_(PEC) surfaces "$side1 $side2 $bottom1 $top1" 0.0
    C Field_surface_integral surfaces $inner Surface_4
    C Field_volume_integral volumes $v2 Volume_5
} {
    eval $new_materials
    T Length_units cm Frequency {9.5 GHz} Poynting_vector Yes Joule_heating Yes Lorentz_force Yes E_t Yes B_t Yes \
        Power_balance Yes Solver Direct_solver
    A Port_TE10 S$in Port_ID 1 Mod_Ein 1.5 Phas_Ein {0.5 rad}
    A Port_TE10 S$out2 Port_ID 2 Mod_Ein 0
    A Port_TEM S$ring Port_ID 3 Port_use excite Phas_Ein {0.25 rad} Epr_coax 2.1 Mu_coax 1.1
    foreach s "$side1 $side2 $bottom1 $top1" { A PEC S$s }
    A Surface_integral S$inner Surface_ID 4
    A Volume_integral V$v2 Volume_ID 5
}

# Waves, currents and other conditions, with regularized elements and potentials
Run waves {
    eval $classic_materials
    G Length_units mm _Element_type RME_2nd Potentials On Imp_J_charge On Symmetry ZZ Frequency 3e8 PBC_symmetry Cyclic \
        PBC_FB_pha_dif 0.1 PBC_RL_pha_dif 0.2 Geo_error_tol 1e-10 Results_mode GP_4 Output_format Ascii \
        Normals_type Geometric_average AV_continuity Off RME_stabilize Off Initial_guess Read_file \
        Results_in_file Every_step Import_Robin_flux On Import_J_currents On Import_ele_matrix On _Export_fields On \
        Processors 4 Tolerance 1e-4 Max_iterations 1e5 Iteration_step 100 Preconditioner Identity \
        Solver Bi_Conjugate_Gradient B 0 H 0 H(t) 1
    M Robin_coefficients_Plane_waves Multiple_waves On Module_E_field 2 Phase_E_field 0.3 Polarization_X 1 \
        Wave_vector_Z 1 IBC_conductivity_real 0.5 IBC_conductivity_img 0.1 IBC_permittivity_real 2 \
        IBC_permittivity_img 0.2 IBC_permeability_real 3 IBC_permeability_img 0.4
    GiD_CreateData create material Robin_coefficients_Plane_waves Wave_2 \
        [dict values [lrange [GiD_Info Materials Robin_coefficients_Plane_waves] 1 end]]
    M Wave_2 Module_E_field 5 Phase_E_field 0.6 Polarization_X 0 \
        Polarization_Y 1 Wave_vector_X 1 Wave_vector_Z 0
    M Robin_coefficients_Gauss_beam GB_port_match Standard GB_module_E_par 3 GB_phase_E_par 0.1 GB_module_E_per 4 GB_phase_E_per 0.2 \
        GB_radius_par 5 GB_radius_per 6 GB_00_X 1 GB_00_Y 2 GB_00_Z 3 GB_polarization_X 1 GB_wave_vector_Z -1
    M Robin_coefficients_Quasiestatic Robin_coeff_real 7 Robin_coeff_img 8 Module_Flux 9 Phase_Flux 0.7
    M J_cartesian Jx 1 Phx 0.1 Jy 2 Phy 0.2 Jz 3 Phz 0.3
    M J_axisymm Ja 4 Pha 0.4 AX_00_X 1 AX_00_Y 2 AX_00_Z 3 AX_axis_Z 1
    M J_combine Jx 1 Phx 0.1 Jy 2 Phy 0.2 Jz 3 Phz 0.3 Ja 4 Pha 0.4 AX_00_X 1 AX_00_Y 2 AX_00_Z 3 AX_axis_Y 1
    M J_helicoidal Jpol 5 Php 0.5 Jtor 6 Pht 0.6 HL_R_ 7 HL_00_X 1 HL_00_Y 2 HL_00_Z 3 HL_axis_X 1
    M J_plasmam Jpol 5 Php 0.5 Jtor 6 Pht 0.6 PM_M 3 PM_R_ 7 PM_00_X 1 PM_00_Y 2 PM_00_Z 3 PM_axis_X 1
    C FD_current_density volumes $v1 J_cartesian
    C FD_current_density volumes $v2 J_axisymm
    C FD_current_density volumes $v3 J_combine
    C Robin_condition_Full_wave surfaces $in Robin_coefficients_Plane_waves
    C Robin_condition_Full_wave surfaces $out2 Robin_coefficients_Gauss_beam
    C Robin_condition_Full_wave surfaces $ring Robin_coefficients_Quasiestatic
    C Far_field_condition_Full_wave surfaces "$side3 $side4" 1st_ABC
    C Robin_condition_Imported surfaces $top2 IRBCS_2
    C Perfect_Electric_Conductor_(PEC) surfaces $inner 0.0
    C Perfect_Magnetic_Conductor_(PMC) surfaces "$bottom2" 0.0
    C Transversal_Electric_Condition_(TEC) surfaces "$in $out2" 0.0
    C Periodic_Boundary_Condition_(PBC) surfaces $top1 Front
    C Periodic_Boundary_Condition_(PBC) surfaces $bottom1 Back
    C Periodic_Boundary_Condition_(PBC) surfaces $side1 Right
    C Periodic_Boundary_Condition_(PBC) surfaces $side4 Left
    C Point_Voltage_Full_wave points 1 1.0 0.1
    C Line_Voltage_Full_wave lines {1 2} 2.0 0.2
    C Surface_Voltage_Full_wave surfaces 1 3.0 0.3
    C Point_Singularity points 1 3
    C Line_Singularity lines 1 2
    C Surface_Singularity surfaces 1 1
} {
    eval $new_materials
    T Length_units mm Element_type RME_2nd Potentials On Imp_J_charge On Symmetry ZZ Frequency {300 MHz} PBC_symmetry Cyclic \
        PBC_FB_pha_dif {0.1 rad} PBC_RL_pha_dif {0.2 rad} Geo_error_tol 1e-10 Results_mode GP_4 Output_format Ascii \
        Normals_type Geometric_average AV_continuity Off RME_stabilize Off Initial_guess Read_file \
        Results_in_file Every_step Import_Robin_flux On Import_J_currents On Import_ele_matrix On Export_fields Yes \
        Processors 4 Tolerance 1e-4 Max_iterations 1e5 Iteration_step 100 Preconditioner Identity \
        Solver Bi_Conjugate_Gradient B No H No H_t Yes
    A Plane_wave S$in Multiple_waves Yes Module_E_field 2 Phase_E_field {0.3 rad} Polarization 1,0,0 Wave_vector 0,0,1 \
        IBC_conductivity_real 0.5 IBC_conductivity_img 0.1 IBC_permittivity_real 2 IBC_permittivity_img 0.2 \
        IBC_permeability_real 3 IBC_permeability_img 0.4
    foreach {field value} {Enabled Yes Module_E_field 5 Phase_E_field {0.6 rad} Polarization 0,1,0 Wave_vector 1,0,0} {
        Ermes::Tree::SetNode [[Ermes::Tree::Root] selectNodes "//blockdata\[@n='extra_wave'\]/value\[@n='$field'\]"] {*}$value
    }
    A Gaussian_beam S$out2 GB_port_match Standard GB_module_E_par 3 GB_phase_E_par {0.1 rad} GB_module_E_per 4 GB_phase_E_per {0.2 rad} \
        GB_radius_par 5 GB_radius_per 6 GB_origin 1,2,3 GB_polarization 1,0,0 GB_wave_vector 0,0,-1
    A Flux_quasistatic S$ring Robin_coeff_real 7 Robin_coeff_img 8 Module_Flux 9 Phase_Flux {0.7 rad}
    set cartesian {Jx 1 Phx {0.1 rad} Jy 2 Phy {0.2 rad} Jz 3 Phz {0.3 rad}}
    set around {Ja 4 Pha {0.4 rad} J_origin 1,2,3}
    A Current_density V$v1 J_type cartesian {*}$cartesian
    A Current_density V$v2 J_type axisymmetric {*}$around J_axis 0,0,1
    A Current_density V$v3 J_type combined {*}$cartesian {*}$around J_axis 0,1,0
    foreach s "$side3 $side4" { A Far_field S$s }
    A Imported_Robin S$top2 IRBCS_ID 2
    A PEC S$inner
    A PMC S$bottom2
    foreach s "$in $out2" { A TEC S$s }
    A Periodic S$top1 Face Front
    A Periodic S$bottom1 Face Back
    A Periodic S$side1 Face Right
    A Periodic S$side4 Face Left
    A Voltage_Full_wave P1 Module_Voltage 1 Phase_Voltage {0.1 rad}
    A Voltage_Full_wave L1 Module_Voltage 2 Phase_Voltage {0.2 rad}
    A Voltage_Full_wave L2 Module_Voltage 2 Phase_Voltage {0.2 rad}
    A Voltage_Full_wave S1 Module_Voltage 3 Phase_Voltage {0.3 rad}
    A Singularity P1 Ungaged_layers 3
    A Singularity L1 Ungaged_layers 2
    A Singularity S1 Ungaged_layers 1
}

# Electrostatic with results at the elements, custom length and integrals
Run electrostatic {
    eval $classic_materials
    G Problem_mode Electrostatic Frequency 1e9 Length_units custom custom_L_factor 0.0254 Results_mode GP_1 \
        Electrostatic_Joule_heating 0 Export_electrostatic_currents 1 Export__Id 4 Export_Ph 0.5
    C Point_Voltage_Electrostatic points 1 1.0
    C Line_Voltage_Electrostatic lines 1 2.0
    C Surface_Voltage_Electrostatic surfaces 1 3.0
    M Robin_coefficients_Electrostatic Robin_coeff 2 Flux 3
    C Robin_condition_Electrostatic surfaces $out2 Robin_coefficients_Electrostatic
    C Field_surface_integral surfaces "$inner" Surface_4
    C Field_surface_integral surfaces "$in" Surface_1
    C Field_volume_integral volumes $v2 Volume_5
    C Perfect_Electric_Conductor_(PEC) surfaces $side1 0.0
} {
    eval $new_materials
    T Problem_mode Electrostatic Length_units custom custom_L_factor 0.0254 Results_mode GP_1 \
        Electrostatic_Joule_heating No Export_electrostatic_currents Yes Export_Id 4 Export_Ph {0.5 rad}
    A Voltage_Electrostatic P1 Voltage 1
    A Voltage_Electrostatic L1 Voltage {0.002 kV}
    A Voltage_Electrostatic S1 Voltage 3
    A Flux_electrostatic S$out2 Robin_coeff 2 Flux 3
    A Surface_integral S$inner Surface_ID 4
    A Surface_integral S$in Surface_ID 1
    A Volume_integral V$v2 Volume_ID 5
    A PEC S$side1
}

# Cold plasma
foreach name {ne.dat Be.dat} { close [open $out/model.gid/$name w] }
Run plasma {
    GiD_AssignData material Vacuum volumes "$v1 $v3"
    GiD_AssignData material Cold_plasma volumes $v2
    G Problem_mode Cold_plasma Length_units dm _Element_type LL2P_3sb Frequency 5e9 E_perpendicular 1 E_parallel 1 \
        Permittivity_tensor 1 E_perpendicular_(t) 1 E_parallel_(t) 1 LL2P_smooth On LL2P_stabilize On Solving_mode Read_X
    M Cold_plasma Geometry_extrapolation Curved Poloidal_ne_curvature 1.5 Poloidal_Be_curvature 2.5 L1_00_X 1 \
        L1_00_Y 2 L1_00_Z 3 TK_00_X 4 TK_00_Y 5 TK_00_Z 6 TK_axis_Z 1 ne_file_path ne.dat Be_file_path Be.dat \
        H1_1+_/_ne 0.1 H2_1+_/_ne 0.2 H3_1+_/_ne 0.3 He3_1+_/_ne 0.4 He3_2+_/_ne 0.5 He4_1+_/_ne 0.6 \
        He4_2+_/_ne 0.7 Be9_1+_/_ne 0.8 Be9_2+_/_ne 0.9 Be9_3+_/_ne 1.0 Be9_4+_/_ne 1.1 Ne20_10+_/_ne 1.2 \
        Ni60_20+_/_ne 1.3 W184_25+_/_ne 1.4 Matrix_format Herm-Symm Kij_tolerance 1e-3 E_par_tolerance custom \
        custom_E_par_tol 5e3 Damping_mode ComplexFreq_ele Damping__value 0.01
    C Far_field_condition_Cold_plasma surfaces $out2 LW
    C Periodic_Boundary_Condition_(PBC) surfaces $top2 Front
    C Periodic_Boundary_Condition_(PBC) surfaces $bottom2 Back
    C Perfect_Electric_Conductor_(PEC) surfaces "$side1 $side3" 0.0
    M J_helicoidal Jpol 5 Php 0.5 Jtor 6 Pht 0.6 HL_R_ 7 HL_00_X 1 HL_00_Y 2 HL_00_Z 3 HL_axis_X 1
    M J_plasmam Jpol 5 Php 0.5 Jtor 6 Pht 0.6 PM_M 3 PM_R_ 7 PM_00_X 1 PM_00_Y 2 PM_00_Z 3 PM_axis_X 1
    C FD_current_density volumes $v1 J_helicoidal
    C FD_current_density volumes $v3 J_plasmam
} {
    A material_region V$v1 material Vacuum
    A material_region V$v3 material Vacuum
    A plasma_region V$v2
    T Problem_mode Cold_plasma Length_units dm Element_type LL2P_3sb Frequency {5 GHz} E_perpendicular Yes E_parallel Yes \
        Permittivity_tensor Yes E_perpendicular_t Yes E_parallel_t Yes LL2P_smooth On LL2P_stabilize On Solving_mode Read_X \
        Geometry_extrapolation Curved Poloidal_ne_curvature 1.5 Poloidal_Be_curvature 2.5 L1_origin 1,2,3 \
        TK_origin 4,5,6 TK_axis 0,0,1 ne_file_path ne.dat Be_file_path Be.dat \
        H1_1 0.1 H2_1 0.2 H3_1 0.3 He3_1 0.4 He3_2 0.5 He4_1 0.6 He4_2 0.7 Be9_1 0.8 Be9_2 0.9 Be9_3 1.0 Be9_4 1.1 \
        Ne20_10 1.2 Ni60_20 1.3 W184_25 1.4 Matrix_format Herm-Symm Kij_tolerance 1e-3 E_par_tolerance custom \
        custom_E_par_tol 5e3 Damping_mode ComplexFreq_ele Damping_value 0.01
    A Far_field_plasma S$out2 Plasma_wave_type LW
    A Periodic S$top2 Face Front
    A Periodic S$bottom2 Face Back
    foreach s "$side1 $side3" { A PEC S$s }
    set torus {Jpol 5 Php {0.5 rad} Jtor 6 Pht {0.6 rad} J_R 7 J_origin 1,2,3 J_axis 1,0,0}
    A Current_density V$v1 J_type helicoidal {*}$torus
    A Current_density V$v3 J_type plasma_mode {*}$torus PM_M 3
}

Run sweep {
    eval $classic_materials
    G Symmetry 3D Frequency 1e9 _Element_type EDG_2nd Sweep_frequency_mode 1 Initial_frequency 1e9 Final_frequency 2e9 Step_frequency 0.5e9 \
        Solving_mode Build_B Power_balance 1 \
        Contact_detect Ignore Solver External_solver Solver_executable python Solver_parameters {./my solver.py -x}
} {
    eval $new_materials
    T Element_type EDG_2nd Frequency_mode sweep Initial_frequency 1 Final_frequency 2 Step_frequency {500 MHz} \
        Solving_mode Build_B Power_balance Yes \
        Contact_detect Ignore Solver External_solver Solver_executable python Solver_parameters {{./my solver.py -x}}
}

# Gaussian beam with the default absorption
Run beam {
    eval $classic_materials
    G Symmetry 3D Frequency 1e9
    M Robin_coefficients_Gauss_beam GB_module_E_par 3 GB_radius_par 5 GB_radius_per 6 GB_polarization_Y 1 GB_wave_vector_X 1
    C Robin_condition_Full_wave surfaces $in Robin_coefficients_Gauss_beam
} {
    eval $new_materials
    A Gaussian_beam S$in GB_module_E_par 3 GB_radius_par 5 GB_radius_per 6 GB_polarization 0,1,0 GB_wave_vector 1,0,0
}

Run complex {
    eval $classic_materials
    G _Element_type RME_1st Frequency 1e9 Symmetry XY Complex_frequency_mode 1 Real_s 2.5 Imag_s 50 J 0 LL2P_keep_div Off Geo_error_tol 1e-1
} {
    eval $new_materials
    T Element_type RME_1st Symmetry XY Frequency_mode complex Real_s 2.5 Imag_s 50 J No LL2P_keep_div Off Geo_error_tol 1e-1
}

Run debug {
    eval $classic_materials
    G Symmetry 3D Frequency 1e9 _Element_type LL2P_3sb Solving_mode Debug EDG_stabilize On LL2P_keep_div On Geo_error_tol 0.0
} {
    eval $new_materials
    T Element_type LL2P_3sb Solving_mode Debug EDG_stabilize On LL2P_keep_div On Geo_error_tol 0.0
}

Log END
GiD_Process Mescape Quit No
