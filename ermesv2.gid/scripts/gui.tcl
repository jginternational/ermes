# Menu and toolbar

namespace eval ::Ermes::Gui {
    # global arrays that CreateOtherBitmaps needs
    variable bitmaps
    variable commands
    variable helps
}

proc ::Ermes::Gui::Start {} {
    if { [GidUtils::IsTkDisabled] } {
        return
    }
    CreateMenu
    CreateToolbar
    gid_groups_conds::open_conditions menu
}

proc ::Ermes::Gui::End {} {
    if { [GidUtils::IsTkDisabled] } {
        return
    }
    Ermes::Wizard::Close
    ReleaseToolbar "ERMES bar"
    variable toolbar
    if { [info exists toolbar] && $toolbar ne "" && [winfo exists $toolbar] } {
        destroy $toolbar
    }
    DeleteMenu
    GiDMenu::UpdateMenus
}

# GiDMenu::Delete raises an error if the menu does not exist
proc ::Ermes::Gui::DeleteMenu {} {
    catch { GiDMenu::Delete "ERMES" PRE = }
}

proc ::Ermes::Gui::CreateMenu {} {
    if { [GidUtils::IsTkDisabled] } {
        return
    }
    # options of the classic problemtypes that are not used
    foreach name {Conditions Materials Interval "Interval Data" "Local axes"} {
        GidChangeDataLabel $name ""
    }
    GidAddUserDataOptions [= "Data tree"] [list GidUtils::ToggleWindow CUSTOMLIB] 2

    DeleteMenu
    GiDMenu::Create "ERMES" PRE -1 =
    set position 0
    foreach {name command} [list \
        "Wizard..." Ermes::Wizard::Open \
        "Data tree" [list GidUtils::ToggleWindow CUSTOMLIB] \
        --- "" \
        "Check data" Ermes::Gui::CheckData \
        "Import/export materials..." Ermes::Gui::ImportExportMaterials \
        --- "" \
        "Solver output" [list PWViewOutput] \
        "ERMES web page" [list VisitWeb "https://jginternational.github.io/ermes/"]] {
        GiDMenu::InsertOption "ERMES" [list $name] $position PRE $command "" "" insert =
        incr position
    }
    GiDMenu::UpdateMenus
}

proc ::Ermes::Gui::CreateToolbar { {type "DEFAULT INSIDELEFT"} } {
    set images [list]
    set commands [list]
    set helps [list]
    foreach {image command help} [list \
        wizard     {-np- Ermes::Wizard::Open}             [= "Wizard: set up a typical case step by step"] \
        ---        {}                                     "" \
        problem    {-np- Ermes::Tree::Open problem}       [= "Problem"] \
        materials  {-np- Ermes::Tree::Open materials}     [= "Materials"] \
        volumes    {-np- Ermes::Tree::Open domains}       [= "Material of each volume"] \
        boundary   {-np- Ermes::Tree::Open boundaries}    [= "Boundary conditions"] \
        port       {-np- Ermes::Tree::Open ports}         [= "Ports and incident waves"] \
        source     {-np- Ermes::Tree::Open sources}       [= "Current sources"] \
        results    {-np- Ermes::Tree::Open results}       [= "Results"] \
        ---        {}                                     "" \
        mesh       {Meshing Generate}                     [= "Generate mesh"] \
        check      {-np- Ermes::Gui::CheckData}           [= "Check the data"] \
        calculate  {Utilities Calculate}                  [= "Calculate"] \
    ] {
        lappend images [expr {$image eq "---" ? $image : "images/toolbar/$image.svg"}]
        lappend commands $command
        lappend helps $help
    }
    set ::Ermes::Gui::bitmaps(0) $images
    set ::Ermes::Gui::commands(0) $commands
    set ::Ermes::Gui::helps(0) $helps
    variable toolbar
    set toolbar [CreateOtherBitmaps Ermes [= "ERMES bar"] ::Ermes::Gui::bitmaps ::Ermes::Gui::commands ::Ermes::Gui::helps \
        $::Ermes::problemtype_dir ::Ermes::Gui::CreateToolbar $type Pre]
    AddNewToolbar "ERMES bar" PreErmesWindowGeom ::Ermes::Gui::CreateToolbar [= "ERMES bar"]
}

# Shows the errors found in the data, or that everything is right
proc ::Ermes::Gui::CheckData {} {
    set errors [Ermes::Validate::Run]
    if { [llength $errors] } {
        WarnWin [Ermes::Validate::Message $errors]
    } else {
        GidUtils::SetWarnLine [= "ERMES: the data are correct. Ready to calculate."]
        MessageBoxOk [= "Check data"] [= "The data are correct. Ready to calculate."] info
    }
}

proc ::Ermes::Gui::ImportExportMaterials {} {
    gid_groups_conds::import_export_materials .gid {//container[@n="materials"]}
}
