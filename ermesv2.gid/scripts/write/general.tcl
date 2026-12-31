# File .dat (problem settings) and files 14 to 18 (solver, frequency and results)

proc ::Ermes::Write::IsElectrostatic {} {
    return [expr {[Ermes::Tree::Get Problem_mode] eq "Electrostatic"}]
}

proc ::Ermes::Write::IsPlasma {} {
    return [expr {[Ermes::Tree::Get Problem_mode] eq "Cold_plasma"}]
}

# single, sweep or complex
proc ::Ermes::Write::FrequencyMode {} {
    if { [IsElectrostatic] } {
        return single
    }
    return [Ermes::Tree::Get Frequency_mode]
}

# Release, Debug or Read
proc ::Ermes::Write::SolvingMode {} {
    if { [FrequencyMode] eq "sweep" } {
        return Release
    }
    return [Ermes::Tree::Get Solving_mode]
}

proc ::Ermes::Write::ToAngular { frequency } {
    return [Num [expr {6.283185307179586476925286766559*$frequency}]]
}

# Writes the command that corresponds to the value of an option
proc ::Ermes::Write::Option { name commands } {
    Command [dict get $commands [Ermes::Tree::Get $name]]
}

proc ::Ermes::Write::General {} {
    set mode [Ermes::Tree::Get Problem_mode]
    set solving_mode [SolvingMode]
    set element_type [Ermes::Tree::Get Element_type]

    Line "// Problem settings"
    Command [dict get {Full_wave Full_Wave Cold_plasma Cold_Plasma Electrostatic Electrostatic} $mode]
    if { $mode eq "Full_wave" } {
        set symmetry 3D
        if { [Ermes::Tree::SymmetryIsAvailable] } {
            set symmetry [Ermes::Tree::Get Symmetry]
        }
        Command [dict get {3D Exyz_3D XY Exy_3D ZZ Ez_3D AY Ea_3D} $symmetry]
    }
    set tolerance [Ermes::Tree::Get Geo_error_tol]
    switch $tolerance {
        0.0     { Command GeoTol_0 }
        1e-1    { Command GeoTol_1 }
        default { Command GeoTol_[string map {e- em} $tolerance] }
    }
    Option PBC_symmetry {Cyclic PBC_Cyclic Periodic PBC_Periodic}
    Command ${solving_mode}_Mode
    Command $element_type
    Command Potentials_[Ermes::Tree::Get Potentials]
    Command AV_Continuity_[Ermes::Tree::Get AV_continuity]
    Option Results_mode {Nodes Results_On_Nodes GP_1 Results_On_1GP GP_4 Results_On_4GP}
    Command LL2P_Smoothing_[Ermes::Tree::Get LL2P_smooth]
    Option Normals_type {Area_weighted Area_Weighted_Normals Geometric_average Geometric_Average_Normals}
    Command RMED_Stab_[Ermes::Tree::Get RME_stabilize]
    Command EDGE_Stab_[Ermes::Tree::Get EDG_stabilize]
    Command LL2P_Stab_[Ermes::Tree::Get LL2P_stabilize]
    Option Initial_guess {Read_file Read_Guess_On Nil_vector Read_Guess_Off}
    Option Results_in_file {No Write_Solution_Off Every_step Write_Solution_Steps Final_step Write_Solution_Final}
    Command Import_Robin_[Ermes::Tree::Get Import_Robin_flux]
    Command Import_J_[Ermes::Tree::Get Import_J_currents]
    Command Import_VEM_[Ermes::Tree::Get Import_ele_matrix]
    Command Export_Fields_[expr {[Ermes::Tree::IsOn Export_fields] ? "On" : "Off"}]
    Command Results_Format_[Ermes::Tree::Get Output_format]
    Command [Ermes::Tree::Get Processors]pr
    switch [FrequencyMode] {
        single  { Command Load_Angular_Frequency }
        complex { Command Load_Complex_Frequency }
        sweep {
            set values [lmap name {Initial_frequency Final_frequency Step_frequency} {
                ToAngular [Ermes::Tree::Get $name]
            }]
            Line "SweepFrequency = vTow([join $values ,]);"
        }
    }

    Line
    Line "// Read input files"
    Command Check_Consistency
    Command Read_Nodes_ID_Coord
    Command Read_Material_Properties
    if { $mode ne "Electrostatic" } {
        if { $mode eq "Cold_plasma" } {
            Command Load_Cold_Plasma_Parameters
        }
        Command Load_Plane_Waves_Parameters
        Command Create_High_Order_Nodes
        Option Contact_detect {Manual Make_Contact Ignore Ignr_Contact}
        Command Impose_PBC
        Command Read_Dirichlet_Elements
        if { $mode eq "Cold_plasma" } {
            Command Set_E_Parallel_ToZero
        }
        Command Read_Nodes_Singular
        foreach layer {2 3 4 5 6} {
            Command Find_Sing_${layer}L
        }
        if { $element_type eq "LL2P_3sb" } {
            Command Collapse_Bubbles
            if { [Ermes::Tree::Get LL2P_keep_div] eq "On" } {
                Command Clear_Singularities
            }
        }
    }
    Command Read_Nodes_Voltages
    Line
    Line "// Initialize building"
    Line "ElementsGroup = Electromagnetic_Group;"
    Line
    switch $solving_mode {
        Debug {
            Line "// Print normals and stop"
            Command Print_High_Order_Mesh
            foreach name {BOUNDARY_NORMALS CONTACT_NORMALS} {
                Line "CalculateNodal($name);"
                Line "PrintOnNodes($name);"
            }
            if { $mode eq "Cold_plasma" } {
                Command Show_All_Plasma_Parameters
            }
            Command End_Debug_Mode
        }
        Read {
            Line "// Read the saved solution"
            Command Read_Solve_Print_File
        }
        default {
            Line "// Build linear system and solve"
            Command Build
        }
    }
}

proc ::Ermes::Write::ExternalSolver {} {
    Line [Ermes::Tree::Get Solver_executable]
    Line [Ermes::Tree::Get Solver_parameters]
}

proc ::Ermes::Write::ExportCurrents {} {
    Line [Ermes::Tree::Get Export_Id]
    Line [Num [Ermes::Tree::Get Export_Ph]]
}

proc ::Ermes::Write::AngularFrequency {} {
    Line "ProblemFrequency = [ToAngular [Ermes::Tree::Get Frequency]];"
}

proc ::Ermes::Write::ComplexFrequency {} {
    Line [Num [Ermes::Tree::Get Real_s]]
    Line [Num [Ermes::Tree::Get Imag_s]]
}

proc ::Ermes::Write::SolveAndPrint {} {
    set max_iterations [expr {int([Ermes::Tree::Get Max_iterations])}]
    set iteration_step [expr {int([Ermes::Tree::Get Iteration_step])}]
    Line "// Solve"
    Line "LinearSolver [Ermes::Tree::Get Preconditioner] = [Ermes::Tree::Get Solver]($max_iterations,$iteration_step,[Num [Ermes::Tree::Get Tolerance]]);"
    Line "ElectromagneticStrategy.Solve(Electromagnetic_Group);"
    Line
    if { [IsElectrostatic] } {
        PrintElectrostatic
    } else {
        PrintFullWave
    }
}

proc ::Ermes::Write::PrintElectrostatic {} {
    Line "// Print results"
    Command Print_High_Order_Mesh
    Command Calculate_Static_E
    if { [Ermes::Tree::IsOn Electrostatic_potential] } {
        Line "PrintOnNodes(V);"
    }
    foreach {name command} {
        Electrostatic_E_field         Show_Static_E
        Electrostatic_current_density Show_Static_J
        Electrostatic_Joule_heating   Show_Static_Joule_Heating
        Export_electrostatic_currents Export_Static_Currents
    } {
        if { [Ermes::Tree::IsOn $name] } {
            Command $command
        }
    }
    Command Read_Projector_Elements
    Command Print_Static_Projections
}

proc ::Ermes::Write::PrintFullWave {} {
    set frequency_mode [FrequencyMode]
    Line "// Calculate fields"
    foreach field {E H B J} {
        Command Calculate_$field
    }
    Command Read_Projector_Elements
    if { $frequency_mode eq "sweep" } {
        return
    }
    Line
    Line "// Print results"
    Command Print_Field_Projections
    Command Print_High_Order_Mesh
    foreach field {E H J B} {
        # the animation needs the complex field
        if { [Ermes::Tree::IsOn $field] || [Ermes::Tree::IsOn ${field}_t] } {
            Line "Print(IMAG_$field);"
            Line "Print(REAL_$field);"
            Line "Calculate(MOD_$field);"
            Line "Print(MOD_$field);"
        }
    }
    # the time averages and the animation are not defined for complex frequencies
    if { $frequency_mode eq "complex" } {
        return
    }
    set results {Poynting_vector Show_Poynting_Vector}
    set time_results {
        E_t {Calculate(E); Print(E);}
        B_t {Calculate(B); Print(B);}
        H_t {Calculate(H); Print(H);}
        J_t {Calculate(J); Print(J);}
    }
    if { [IsPlasma] } {
        lappend results Electron_density Show_Electron_Density External_B_field Show_B_External \
            Permittivity_tensor Show_Permittivity_Tensor E_parallel Show_E_Parallel \
            E_perpendicular Show_E_Perpendicular
        lappend time_results E_parallel_t {{ProblemType = Show_Eparallel_t;}} \
            E_perpendicular_t {{ProblemType = Show_Eperpendicular_t;}}
    } else {
        lappend results Joule_heating Show_Joule_Heating Lorentz_force Show_Lorentz_Force
    }
    foreach {name command} $results {
        if { [Ermes::Tree::IsOn $name] } {
            Command $command
        }
    }
    set body [list]
    foreach {name commands} $time_results {
        if { [Ermes::Tree::IsOn $name] } {
            lappend body {*}$commands
        }
    }
    if { [llength $body] } {
        set period [expr {1.0/[Ermes::Tree::Get Frequency]}]
        set step [expr {$period/32}]
        # 32 steps: the end is between two steps to be independent of the rounding
        set end [format %.30f [expr {$period+0.5*$step}]]
        set step [format %.30f $step]
        Line
        Line "// Time domain results"
        Line "for(TIME = $step; TIME < $end; TIME = TIME + $step)"
        Line "{"
        Line "    CreateTimeStep();"
        foreach command $body {
            Line "    $command"
        }
        Line "}"
    }
}
