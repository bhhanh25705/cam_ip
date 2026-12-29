# CAM_IP - Vivado project recreation script
# Vivado 2022.2 | Digilent Arty A7-35T
#
# From the repository root, using a Vivado-enabled shell:
#   vivado -mode batch -source scripts/create_project.tcl -tclargs core
#   vivado -mode batch -source scripts/create_project.tcl -tclargs vip
#   vivado -mode batch -source scripts/create_project.tcl -tclargs hw
#
# Each mode creates a new project in build/ without overwriting sources.

proc cam_require_file {path} {
    if {![file isfile $path]} {
        error "Required source file not found: $path"
    }
}

proc cam_prepare_project {root mode} {
    set part  xc7a35ticsg324-1L
    set board digilentinc.com:arty-a7-35:part0:1.0
    set ip_src [file join $root ip_repo cam_ip_1_0]
    set core_src [file join $ip_src hdl cam_core.vhd]
    set core_tb  [file join $ip_src src tb_cam_core.vhd]
    set vip_tb [file join $root cam_ip_sim cam_ip_sim.srcs sim_1 new cam_ip_tb.sv]

    switch -- $mode {
        core {
            set name cam_core_sim
            cam_require_file $core_src
            cam_require_file $core_tb
        }
        vip {
            set name cam_ip_sim
            set bd_name design_1
            set bd_src [file join $root cam_ip_sim cam_ip_sim.srcs sources_1 bd $bd_name]
            cam_require_file $vip_tb
        }
        hw {
            set name cam_system
            set bd_name system
            set bd_src [file join $root cam_system cam_system.srcs sources_1 bd $bd_name]
        }
        default {
            error "Invalid mode '$mode'. Choose core, vip or hw."
        }
    }

    if {$mode ne "core"} {
        cam_require_file [file join $ip_src component.xml]
        cam_require_file [file join $bd_src $bd_name.bd]

        if {[llength [get_board_parts -quiet $board]] == 0} {
            error "Board definition $board not found. Install the matching Digilent Arty A7-35T board files in Vivado."
        }
    }

    set project_dir [file join $root build $name]
    if {[file exists $project_dir]} {
        error "Project directory already exists: $project_dir. Move or rename it before rebuilding."
    }

    if {[current_project -quiet] ne ""} {
        error "Close the currently open Vivado project before running this script."
    }

    if {[version -short] ne "2022.2"} {
        puts "WARNING: The original design uses Vivado 2022.2. IP compatibility may differ."
    }

    file mkdir [file dirname $project_dir]
    create_project $name $project_dir -part $part
    set_property simulator_language Mixed [current_project]

    if {$mode eq "core"} {
        # Standalone CAM core simulation: only the core and its testbench.
        set_property target_language VHDL [current_project]
        import_files -fileset sources_1 -norecurse [list $core_src]
        import_files -fileset sim_1     -norecurse [list $core_tb]

        set_property top cam_core [get_filesets sources_1]
        set_property top tb_cam_core [get_filesets sim_1]

    } else {
        # Both original block designs use Verilog HDL wrappers.
        set_property board_part $board [current_project]
        set_property target_language Verilog [current_project]

        # Use a private copy of the packaged CAM IP in the new project.
        set ip_parent [file join $project_dir ip_repo]
        file mkdir $ip_parent
        set local_ip [file join $ip_parent cam_ip_1_0]
        file copy $ip_src $local_ip
        set_property ip_repo_paths [list $local_ip] [current_fileset]
        update_ip_catalog

        # Copy the complete block design directory, including XCI files.
        # Preserve the original block design name and address map.
        set bd_parent [file join $project_dir ${name}.srcs sources_1 bd]
        file mkdir $bd_parent
        set local_bd_dir [file join $bd_parent $bd_name]
        file copy $bd_src $local_bd_dir
        set local_bd [file join $local_bd_dir $bd_name.bd]

        read_bd $local_bd
        open_bd_design $local_bd
        validate_bd_design
        save_bd_design

        set bd_obj [get_files -quiet $local_bd]
        if {[llength $bd_obj] != 1} {
            error "Could not resolve block design: $local_bd"
        }

        generate_target all $bd_obj
        make_wrapper -files $bd_obj -top -import
        set_property top ${bd_name}_wrapper [get_filesets sources_1]

        if {$mode eq "vip"} {
            # Keep the original design_1/axi_vip_0 hierarchy.
            import_files -fileset sim_1 -norecurse [list $vip_tb]
            set_property top cam_ip_tb [get_filesets sim_1]
        } else {
            set_property top system_wrapper [get_filesets sim_1]
        }
    }

    update_compile_order -fileset sources_1
    update_compile_order -fileset sim_1
    close_project

    puts "Project created: [file join $project_dir $name.xpr]"
}

if {[llength [info commands create_project]] == 0} {
    error "Run this script in Vivado, not in the plain Tcl interpreter."
}

if {![info exists argv] || [llength $argv] != 1} {
    error "Usage: vivado -mode batch -source scripts/create_project.tcl -tclargs core|vip|hw"
}

set script_dir [file dirname [file normalize [info script]]]
set repo_root [file dirname $script_dir]
cam_prepare_project $repo_root [lindex $argv 0]
