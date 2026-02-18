## gen_fsbl.tcl — Generate FSBL from HDF using hsi
## Run: C:/Xilinx/SDK/2019.1/bin/xsct.bat tcl/gen_fsbl.tcl

set project_dir [file normalize [file dirname [info script]]/..]
set hdf_file "$project_dir/output/hw/chipdemo.hdf"
set fsbl_dir "$project_dir/output/fsbl"

if {![file exists $hdf_file]} {
    puts "ERROR: HDF not found: $hdf_file"
    puts "  Run build first to generate it."
    exit 1
}

puts "============================================"
puts " Generating FSBL from HDF"
puts "============================================"

# Clean previous
file delete -force $fsbl_dir

# Open hardware design
set hw [hsi::open_hw_design $hdf_file]

# Generate FSBL application
hsi::generate_app -hw $hw -os standalone -proc ps7_cortexa9_0 \
    -app zynq_fsbl -dir $fsbl_dir

hsi::close_hw_design $hw

puts "\n>>> FSBL source generated in: $fsbl_dir"
puts ">>> Building FSBL..."

# Build FSBL using make
cd $fsbl_dir
exec make clean
exec make

puts "\n============================================"
puts " FSBL built: $fsbl_dir/fsbl.elf"
puts "============================================"
