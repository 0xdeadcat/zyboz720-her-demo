## rebuild_fw.tcl — Quick firmware rebuild only (no bitstream)
## Run: from MSYS2/bash shell (not xsct):
##   export PATH="/c/Xilinx/SDK/2019.1/gnu/aarch32/nt/gcc-arm-none-eabi/bin:$PATH"
##   cd sdk_workspace/chipdemo_fw/Debug && make clean && make all
##   cp chipdemo_fw.elf ../../../output/
##
## Or use this script from xsct:
##   xsct tcl/rebuild_fw.tcl

set project_dir [file normalize [file dirname [info script]]/..]
set workspace "$project_dir/sdk_workspace"

# Copy updated source files from fw/ to SDK workspace
set fw_dir "$project_dir/fw"
foreach src [glob -nocomplain $fw_dir/*.c $fw_dir/*.h] {
    file copy -force $src "$workspace/chipdemo_fw/src/"
    puts "  Copied: [file tail $src]"
}

# IMPORTANT: Must use Xilinx SDK 2019.1 ARM GCC (8.2), NOT system GCC 14.x
# The BSP (libxil.a) was built with GCC 8.2 — mixing toolchains causes
# undefined instruction exceptions at runtime.

setws $workspace
projects -build -type app -name chipdemo_fw

set fw_elf "$workspace/chipdemo_fw/Debug/chipdemo_fw.elf"
if {![file exists $fw_elf]} {
    set fw_elf "$workspace/chipdemo_fw/Release/chipdemo_fw.elf"
}
file copy -force $fw_elf "$project_dir/output/chipdemo_fw.elf"
puts "Firmware rebuilt: $project_dir/output/chipdemo_fw.elf"
