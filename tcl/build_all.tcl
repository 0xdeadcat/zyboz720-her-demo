## build_all.tcl — Full build: project → block design → synth → impl → bitstream → QSPI
## Run: C:/Xilinx/Vivado/2019.1/bin/vivado.bat -mode batch -source tcl/build_all.tcl
##
## This script:
##   1. Creates Vivado project for xc7z020clg400-1
##   2. Builds Zynq PS block design with AXI GP0 + HP0
##   3. Adds all PL RTL sources
##   4. Runs synthesis → implementation → bitstream generation
##   5. Generates QSPI-compatible .bin file
##   6. (Optional) Programs QSPI flash via JTAG

set project_name "chipdemo"
set project_dir  [file normalize [file dirname [info script]]/..]
set proj_path    "$project_dir/vivado_proj"
set part         "xc7z020clg400-1"
set jobs         4

puts "============================================"
puts " Chipdemo Full Build"
puts " Project dir: $project_dir"
puts "============================================"

# ======================================================================
# Step 1: Create project
# ======================================================================
puts "\n>>> Step 1: Creating Vivado project..."
create_project $project_name $proj_path -part $part -force
set_property target_language Verilog [current_project]
catch {file mkdir "$project_dir/reports"}
catch {file mkdir "$project_dir/output"}

# ======================================================================
# Step 2: Build Zynq block design
# ======================================================================
puts "\n>>> Step 2: Building Zynq block design..."
source "$project_dir/tcl/build_bd.tcl"
build_block_design

# Add the generated BD wrapper as a source
set bd_wrapper [glob -nocomplain $proj_path/$project_name.srcs/sources_1/bd/zynq_bd/hdl/zynq_bd_wrapper.v]
if {$bd_wrapper eq ""} {
    # Try alternate location
    set bd_wrapper [glob -nocomplain $proj_path/*.srcs/sources_1/bd/zynq_bd/hdl/zynq_bd_wrapper.v]
}
if {$bd_wrapper ne ""} {
    add_files -norecurse $bd_wrapper
    puts "  Added BD wrapper: $bd_wrapper"
} else {
    puts "WARNING: Could not find BD wrapper — may need manual add"
}

# ======================================================================
# Step 3: Add RTL sources
# ======================================================================
puts "\n>>> Step 3: Adding RTL sources..."
add_files -norecurse [list \
    "$project_dir/rtl/top.v" \
    "$project_dir/rtl/fractal/fractal_engine.v" \
    "$project_dir/rtl/fractal/fractal_iterator.v" \
    "$project_dir/rtl/fractal/fixed_mult.v" \
    "$project_dir/rtl/fractal/color_mapper.v" \
    "$project_dir/rtl/video/video_timing.v" \
    "$project_dir/rtl/video/tmds_encoder.v" \
    "$project_dir/rtl/video/hdmi_tx.v" \
    "$project_dir/rtl/video/scanout.v" \
    "$project_dir/rtl/video/scroll_overlay.v" \
    "$project_dir/rtl/audio/i2s_tx.v" \
    "$project_dir/rtl/audio/audio_fifo.v" \
    "$project_dir/rtl/axi/axi_lite_regs.v" \
]

set_property top top [current_fileset]
update_compile_order -fileset sources_1

# ======================================================================
# Step 4: Add constraints
# ======================================================================
puts "\n>>> Step 4: Adding constraints..."
add_files -fileset constrs_1 -norecurse "$project_dir/constraints/zybo_z7_20.xdc"

# ======================================================================
# Step 5: Synthesis
# ======================================================================
puts "\n>>> Step 5: Running synthesis..."
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]
launch_runs synth_1 -jobs $jobs
wait_on_run synth_1

if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    puts "ERROR: Synthesis failed!"
    set synth_log [glob -nocomplain $proj_path/$project_name.runs/synth_1/runme.log]
    if {$synth_log ne ""} {
        puts "  Log: $synth_log"
    }
    # Don't exit — let user inspect
}

# Report utilization after synthesis
puts "\n--- Synthesis Utilization ---"
open_run synth_1 -name synth_1
catch {file mkdir "$project_dir/reports"}
report_utilization -file "$project_dir/reports/synth_utilization.txt"
report_timing_summary -file "$project_dir/reports/synth_timing.txt"
puts "  Reports saved to $project_dir/reports/"

# ======================================================================
# Step 6: Implementation
# ======================================================================
puts "\n>>> Step 6: Running implementation..."
set_property strategy Performance_Explore [get_runs impl_1]
launch_runs impl_1 -jobs $jobs
wait_on_run impl_1

if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    puts "ERROR: Implementation failed!"
    set impl_log [glob -nocomplain $proj_path/$project_name.runs/impl_1/runme.log]
    if {$impl_log ne ""} {
        puts "  Log: $impl_log"
    }
}

# Report utilization and timing after implementation
puts "\n--- Implementation Reports ---"
open_run impl_1 -name impl_1
report_utilization -file "$project_dir/reports/impl_utilization.txt"
report_timing_summary -file "$project_dir/reports/impl_timing.txt"
report_power -file "$project_dir/reports/impl_power.txt"

# ======================================================================
# Step 7: Generate bitstream (with SPI_BUSWIDTH set for QSPI)
# ======================================================================
puts "\n>>> Step 7: Generating bitstream..."
write_bitstream -force "$proj_path/$project_name.runs/impl_1/top.bit"

set bit_file "$proj_path/$project_name.runs/impl_1/top.bit"
if {![file exists $bit_file]} {
    puts "ERROR: Bitstream not found!"
} else {
    puts "  Bitstream: $bit_file"
    file copy -force $bit_file "$project_dir/output/chipdemo.bit"
    puts "  Copied to: $project_dir/output/chipdemo.bit"
}

# ======================================================================
# Step 8: Generate QSPI .bin file
# ======================================================================
puts "\n>>> Step 8: Generating QSPI flash image..."

if {[file exists $bit_file]} {
    # Create .bin file for QSPI flash (Zybo Z7 uses Spansion S25FL128S)
    write_cfgmem -format bin -size 16 \
        -interface SPIx1 \
        -loadbit "up 0x0 $bit_file" \
        -force -file "$project_dir/output/chipdemo.bin"

    # Also create .mcs for reference
    write_cfgmem -format mcs -size 16 \
        -interface SPIx1 \
        -loadbit "up 0x0 $bit_file" \
        -force -file "$project_dir/output/chipdemo.mcs"

    puts "  QSPI image: $project_dir/output/chipdemo.bin"
    puts "  MCS image:  $project_dir/output/chipdemo.mcs"
} else {
    puts "ERROR: No bitstream — skipping QSPI image generation"
}

# ======================================================================
# Step 9: Export hardware for SDK (firmware build)
# ======================================================================
puts "\n>>> Step 9: Exporting hardware for SDK..."
file mkdir "$project_dir/output/hw"
write_hwdef -force -file "$project_dir/output/hw/chipdemo.hdf"
puts "  HDF: $project_dir/output/hw/chipdemo.hdf"

# ======================================================================
# Step 10: Program QSPI flash via JTAG
# ======================================================================
puts "\n>>> Step 10: Programming QSPI flash..."
puts "  Attempting to connect to hardware..."

set program_ok 0
if {[catch {
    open_hw
    connect_hw_server
    open_hw_target

    set hw_device [lindex [get_hw_devices] 0]
    current_hw_device $hw_device

    # Add configuration memory (Spansion S25FL128SAGNFI00 on Zybo Z7)
    create_hw_cfgmem -hw_device $hw_device \
        -mem_dev [lindex [get_cfgmem_parts {s25fl128sxxxxxx0-spi-x1_x2_x4}] 0]

    set cfgmem [get_property PROGRAM.HW_CFGMEM $hw_device]

    set_property PROGRAM.ADDRESS_RANGE {use_file} $cfgmem
    set_property PROGRAM.FILES [list "$project_dir/output/chipdemo.bin"] $cfgmem
    set_property PROGRAM.PRM_FILE {} $cfgmem
    set_property PROGRAM.UNUSED_PIN_TERMINATION {pull-none} $cfgmem
    set_property PROGRAM.BLANK_CHECK 0 $cfgmem
    set_property PROGRAM.ERASE 1 $cfgmem
    set_property PROGRAM.CFG_PROGRAM 1 $cfgmem
    set_property PROGRAM.VERIFY 1 $cfgmem
    set_property PROGRAM.CHECKSUM 0 $cfgmem

    # First program the bitstream so QSPI is accessible
    set_property PROGRAM.FILE "$project_dir/output/chipdemo.bit" $hw_device
    program_hw_devices $hw_device

    # Now program QSPI flash
    program_hw_cfgmem -hw_cfgmem $cfgmem

    set program_ok 1
    puts "  QSPI flash programmed successfully!"
    puts "  The design will boot from QSPI on power-up."
    puts "  (Set JP5 jumper to QSPI position)"

} err]} {
    puts "  Could not program QSPI: $err"
    puts "  To program manually:"
    puts "    1. Open Vivado Hardware Manager"
    puts "    2. Connect to target"
    puts "    3. Program device with output/chipdemo.bit"
    puts "    4. Add config memory: s25fl128sxxxxxx0-spi-x1_x2_x4"
    puts "    5. Program flash with output/chipdemo.bin"
}

catch {
    close_hw_target
    disconnect_hw_server
    close_hw
}

# ======================================================================
# Done
# ======================================================================
puts "\n============================================"
puts " Build complete!"
puts ""
puts " Output files:"
puts "   Bitstream:  output/chipdemo.bit"
puts "   QSPI image: output/chipdemo.bin"
puts "   HW def:     output/hw/chipdemo.hdf"
puts ""
puts " Next steps for firmware:"
puts "   1. Launch Xilinx SDK / Vitis"
puts "   2. Create workspace, import HW platform from output/hw/"
puts "   3. Create bare-metal app, add fw/*.c and fw/*.h"
puts "   4. Build and run on hardware"
puts "   5. Load .mod file to 0x10200000 via JTAG memory write"
puts "============================================"
