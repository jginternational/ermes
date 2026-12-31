# Writes the input files of the solver: <project>.dat and <project>-1.dat ... <project>-19.dat
#
# The parser of the solver does not understand exponents (1e-6), only fixed notation.

namespace eval ::Ermes::Write {
    # file name without extension
    variable base
    # list of {title assignments}, the position (from 1) is the id in PROPERTIES[id]
    variable properties
    # material name -> id in PROPERTIES
    variable material_ids
    # <group> dom node -> id in PROPERTIES
    variable group_ids
}

proc ::Ermes::Write::All { filename } {
    variable base
    variable properties
    variable material_ids
    variable group_ids

    set base [file rootname $filename]
    set properties [list]
    set material_ids [dict create]
    set group_ids [dict create]

    # The files with elements register the properties that they use, so they go before
    # the file 11, that writes them
    File ""  General
    File -1  Nodes
    File -2  Voltages
    File -3  SingularNodes
    File -4  VolumeElements
    File -5  CurrentElements
    File -6  DirichletElements
    File -7  RobinElements
    File -8  PeriodicElements
    File -9  ContactElements
    File -10 IntegralElements
    File -11 Properties
    File -12 Plasma
    File -13 PlaneWaves
    File -14 ExternalSolver
    File -15 ExportCurrents
    File -16 AngularFrequency
    File -17 ComplexFrequency
    File -18 SolveAndPrint
    File -19 ImportedRobinElements
}

proc ::Ermes::Write::File { suffix writer } {
    variable base
    GiD_WriteCalculationFile init "$base$suffix.dat"
    try {
        $writer
    } finally {
        GiD_WriteCalculationFile end
    }
}

proc ::Ermes::Write::Line { {text ""} } {
    GiD_WriteCalculationFile puts $text
}

proc ::Ermes::Write::Command { value } {
    Line "ProblemType = $value;"
}

proc ::Ermes::Write::Num { value } {
    return [format %.18f $value]
}

# {1 2 3} -> 1.0...,2.0...,3.0...
proc ::Ermes::Write::Nums { values } {
    return [join [lmap value $values {Num $value}] ,]
}

# Multiplies the values by the factor that converts model units to metres
proc ::Ermes::Write::Scale { values } {
    set factor [Ermes::Tree::LengthFactor]
    return [lmap value $values {expr {$factor*$value}}]
}

############################## mesh of a group ##############################

# Triangular faces of a group: list of {n1 n2 n3 tetrahedron}
# A face between two volumes belongs to two tetrahedra, but it is returned only once
proc ::Ermes::Write::GroupFaces { group } {
    set text [GiD_WriteCalculationFile elements -return -elemtype Tetrahedra -elements_faces faces \
        -print_faces_conecs [dict create $group "%d %d %d %d "]]
    set faces [list]
    foreach {tetrahedron a b c} $text {
        set key [lsort -integer [list $a $b $c]]
        if { ![info exists found($key)] } {
            set found($key) 1
            lappend faces [list $a $b $c $tetrahedron]
        }
    }
    return $faces
}

# Writes the faces of several groups. formats: group -> format for the three nodes
proc ::Ermes::Write::Faces { formats } {
    dict for {group format} $formats {
        foreach face [GroupFaces $group] {
            Line [format $format {*}[lrange $face 0 2]]
        }
    }
}

# Writes the tetrahedra of several groups. formats: group -> format for the four nodes
proc ::Ermes::Write::Tetrahedra { formats } {
    if { [dict size $formats] } {
        GiD_WriteCalculationFile connectivities -elemtype Tetrahedra -elements_faces elements \
            [dict map {group format} $formats {string cat "%.0s" $format "\n"}]
    }
}

# formats by group of a condition whose data are written in PROPERTIES.
# command: name of the element, make_property: proc to register the data of a group
proc ::Ermes::Write::GroupFormats { condition_name command nnode make_property } {
    set formats [dict create]
    foreach gNode [Ermes::Tree::ActiveGroups $condition_name] {
        dict set formats [$gNode @n] "$command\([string repeat %d, $nnode][GroupId $gNode $make_property]);"
    }
    return $formats
}

# connectivities of a tetrahedron
proc ::Ermes::Write::TetrahedronNodes { id } {
    return [lrange [GiD_Mesh get element $id connectivities] 0 3]
}
