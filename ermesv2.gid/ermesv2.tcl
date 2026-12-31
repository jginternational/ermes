# ERMES problemtype for GiD: events and menus

namespace eval ::Ermes {
    variable problemtype_dir ""
}

################################ GiD events ################################

proc GiD_Event_InitProblemtype { dir } {
    set ::Ermes::problemtype_dir $dir
    foreach name {tree ports validate write/write write/mesh write/properties write/general} {
        source [file join $dir scripts $name.tcl]
    }
}

proc GiD_Event_AfterWriteCalculationFile { filename errorflag } {
    if { ![info exists gid_groups_conds::doc] } {
        WarnWin [= "Error: data not OK"]
        return -cancel-
    }
    set errors [Ermes::Validate::Run]
    if { [llength $errors] } {
        WarnWin "[= {The calculation can't start:}]\n\n- [join $errors "\n- "]"
        return -cancel-
    }
    if { [catch { Ermes::Write::All $filename }] } {
        WarnWin [= "Error when preparing data for analysis (%s)" $::errorInfo]
        return -cancel-
    }
}

################################# utilities #################################

# Folder of the model, empty if it has not been saved
proc ::Ermes::ProjectDirectory {} {
    set name [GiD_Info Project ModelName]
    if { $name eq "UNNAMED" } {
        return ""
    }
    return [file rootname $name].gid
}
