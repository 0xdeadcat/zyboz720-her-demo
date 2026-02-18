## gen_qspi.tcl — Create QSPI flash image from existing bitstream
## Run: vivado -mode batch -source tcl/gen_qspi.tcl

set project_dir [file normalize [file dirname [info script]]/..]

set bit_file "$project_dir/output/chipdemo.bit"
if {![file exists $bit_file]} {
    # Try the impl run location
    set bit_file "$project_dir/vivado_proj/chipdemo.runs/impl_1/top.bit"
}

if {![file exists $bit_file]} {
    puts "ERROR: Bitstream not found!"
    puts "  Run a full build first: vivado -mode batch -source tcl/build_all.tcl"
    exit 1
}

catch {file mkdir "$project_dir/output"}

puts "============================================"
puts " Chipdemo QSPI Image Generator"
puts " Bitstream: $bit_file"
puts "============================================"

# Generate .bin for QSPI flash (SPIx1 — compatible with any bitstream)
puts "\n>>> Generating QSPI .bin..."
write_cfgmem -format bin -size 16 \
    -interface SPIx1 \
    -loadbit "up 0x0 $bit_file" \
    -force -file "$project_dir/output/chipdemo.bin"
puts "  Done: $project_dir/output/chipdemo.bin"

# Generate .mcs for reference
puts "\n>>> Generating .mcs..."
write_cfgmem -format mcs -size 16 \
    -interface SPIx1 \
    -loadbit "up 0x0 $bit_file" \
    -force -file "$project_dir/output/chipdemo.mcs"
puts "  Done: $project_dir/output/chipdemo.mcs"

# Export HDF if project exists
set proj_file "$project_dir/vivado_proj/chipdemo.xpr"
if {[file exists $proj_file]} {
    puts "\n>>> Exporting HDF..."
    open_project $proj_file
    open_run impl_1 -name impl_1
    catch {file mkdir "$project_dir/output/hw"}
    write_hwdef -force -file "$project_dir/output/hw/chipdemo.hdf"
    puts "  Done: $project_dir/output/hw/chipdemo.hdf"
}

puts "\n============================================"
puts " QSPI image generation complete!"
puts " Output:"
puts "   Bitstream:  output/chipdemo.bit"
puts "   QSPI image: output/chipdemo.bin"
puts "   MCS image:  output/chipdemo.mcs"
if {[file exists $proj_file]} {
    puts "   HW def:     output/hw/chipdemo.hdf"
}
puts "============================================"
