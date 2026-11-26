# Custom Yosys TCL template for FuseSoC/Edalize apicula flow using yosys-slang
# so full SystemVerilog (packages, imports, typed enums) synthesizes cleanly.
yosys plugin -i slang
yosys -import
source edalize_yosys_procs.tcl

set sv_files {}
proc read_verilog {args} {
    global sv_files
    lappend sv_files [lindex $args end]
}

read_files
eval read_slang -DSYNTHESIS --top $top $sv_files
synth $top
write_json $name.json
