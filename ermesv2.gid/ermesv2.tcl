# ERMES problemtype for GiD: events

namespace eval ::Ermes {
    variable problemtype_dir ""
}

################################ GiD events ################################

proc GiD_Event_InitProblemtype { dir } {
    set ::Ermes::problemtype_dir $dir
    foreach name {tree ports validate write/write write/mesh write/properties write/general gui wizard} {
        source [file join $dir scripts $name.tcl]
    }
    Ermes::Gui::Start
}

proc GiD_Event_EndProblemtype {} {
    Ermes::Gui::End
}

proc GiD_Event_ChangedLanguage { language } {
    Ermes::Gui::CreateMenu
}

proc GiD_Event_AfterWriteCalculationFile { filename errorflag } {
    if { ![info exists gid_groups_conds::doc] } {
        WarnWin [= "Error: data not OK"]
        return -cancel-
    }
    set errors [Ermes::Validate::Run]
    if { [llength $errors] } {
        WarnWin [Ermes::Validate::Message $errors]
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
