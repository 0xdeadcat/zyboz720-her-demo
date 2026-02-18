## create_project.tcl — Vivado project creation and file import
## Run: vivado -mode batch -source tcl/create_project.tcl
## Or from Vivado Tcl console: source tcl/create_project.tcl

set project_name "chipdemo"
set project_dir  "[file normalize [file dirname [info script]]/..]"
set proj_path    "$project_dir/vivado_proj"

# ========================================================================
# Create project
# ========================================================================
create_project $project_name $proj_path -part xc7z020clg400-1 -force

# Set Zybo Z7-20 board (if board files are installed)
# set_property board_part digilentinc.com:zybo-z7-20:part0:1.1 [current_project]

set_property target_language Verilog [current_project]
set_property simulator_language Verilog [current_project]

# ========================================================================
# Add RTL source files
# ========================================================================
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

# Set top module
set_property top top [current_fileset]

# ========================================================================
# Add constraint files
# ========================================================================
add_files -fileset constrs_1 -norecurse "$project_dir/constraints/zybo_z7_20.xdc"

# ========================================================================
# Add simulation files
# ========================================================================
add_files -fileset sim_1 -norecurse "$project_dir/sim/tb_fractal_iterator.v"
set_property top tb_fractal_iterator [get_filesets sim_1]

# ========================================================================
# Create block design (Zynq PS)
# ========================================================================
source "$project_dir/tcl/build_bd.tcl"

# ========================================================================
# Synthesis settings
# ========================================================================
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]
set_property -name {STEPS.SYNTH_DESIGN.ARGS.MORE OPTIONS} \
    -value {-directive PerformanceOptimized} \
    -objects [get_runs synth_1]

# ========================================================================
# Implementation settings
# ========================================================================
set_property strategy Performance_ExplorePostRoutePhysOpt [get_runs impl_1]

# ========================================================================
# Generate bitstream settings
# ========================================================================
set_property -name {STEPS.WRITE_BITSTREAM.ARGS.BIN_FILE} \
    -value {true} \
    -objects [get_runs impl_1]

# ========================================================================
# Build instructions (uncomment to auto-build)
# ========================================================================
# launch_runs synth_1 -jobs 4
# wait_on_run synth_1
# launch_runs impl_1 -to_step write_bitstream -jobs 4
# wait_on_run impl_1

puts "============================================"
puts " Project created successfully!"
puts " Project location: $proj_path"
puts ""
puts " Next steps:"
puts "   1. Open project in Vivado GUI or run synthesis:"
puts "      launch_runs synth_1 -jobs 4"
puts "   2. Run implementation:"
puts "      launch_runs impl_1 -to_step write_bitstream -jobs 4"
puts "   3. Export hardware for SDK:"
puts "      File → Export → Export Hardware (include bitstream)"
puts "   4. Launch Vitis/SDK and import fw/ sources"
puts "   5. Load .mod file to DDR at 0x10200000 via JTAG"
puts "============================================"
