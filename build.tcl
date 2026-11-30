# Vivado build script: project -> synthesis -> implementation -> bitstream
# Board: COMBO II-DLD, Spartan-7 xc7s75fgga484-1
# (ASCII only on purpose: Vivado on Windows may misread UTF-8 Korean in Tcl files.)
#
# Usage (from the TermProject folder):
#   Command line : vivado -mode batch -source build.tcl -tclargs <top> <key_mode>
#   Tcl Console  : cd <TermProject folder>
#                  set argv {board_test_top 0}
#                  source build.tcl
#   <top>      : board_test_top (device check) or washer_top (demo). Default washer_top
#   <key_mode> : 0 = one pin per key (default), 1 = 4x3 matrix keypad scan
#
# Output:
#   vivado/<top>_k<key_mode>/        Vivado project (open the .xpr in the GUI to look at it)
#   bit/<top>_k<key_mode>.bit        bitstream to program the board
#   bit/<top>_k<key_mode>_*.rpt      utilization / timing / drc reports

set root [file dirname [file normalize [info script]]]
set part xc7s75fgga484-1

# ---- arguments
set top washer_top
set key_mode 0
if {[info exists argv] && [llength $argv] >= 1} { set top [lindex $argv 0] }
if {[info exists argv] && [llength $argv] >= 2} { set key_mode [lindex $argv 1] }
if {[lsearch -exact {washer_top board_test_top} $top] < 0} {
  error "top must be washer_top or board_test_top (got '$top')"
}
if {[lsearch -exact {0 1} $key_mode] < 0} {
  error "key_mode must be 0 or 1 (got '$key_mode')"
}
set name ${top}_k${key_mode}
puts "BUILD: top=$top KEY_MODE=$key_mode part=$part"
puts "BUILD: folder $root"

# Non-ASCII or special characters in the path often break Vivado on Windows
if {![regexp {^[A-Za-z0-9_:/\\. -]+$} $root]} {
  puts "BUILD WARNING: the folder path has non-ASCII or special characters."
  puts "BUILD WARNING: if the build fails, copy TermProject to a plain path such as C:/work/TermProject"
}

# ---- project
set proj_dir [file join $root vivado $name]
create_project -force $name $proj_dir -part $part

set rtl_dir [file join $root rtl]
add_files -norecurse [glob [file join $rtl_dir *.v]]
add_files -norecurse [file join $rtl_dir washer_defs.vh]
set_property file_type {Verilog Header} [get_files washer_defs.vh]
set_property include_dirs $rtl_dir [get_filesets sources_1]
set_property top $top [get_filesets sources_1]
set_property generic "KEY_MODE=$key_mode" [get_filesets sources_1]

add_files -fileset constrs_1 -norecurse [file join $root xdc washer_top.xdc]

# Simulation sources (optional, for waveforms in the GUI: Run Simulation)
set sim_dir [file join $root sim]
add_files -fileset sim_1 -norecurse [list [file join $sim_dir tb_units.v] [file join $sim_dir tb_washer.v] [file join $sim_dir tb_board.v]]
set_property include_dirs $rtl_dir [get_filesets sim_1]
set_property top tb_units [get_filesets sim_1]

update_compile_order -fileset sources_1

# ---- synthesis
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
  error "BUILD FAILED in synthesis: see $proj_dir/$name.runs/synth_1/runme.log"
}
open_run synth_1
set latches [get_cells -hierarchical -quiet -filter {PRIMITIVE_TYPE =~ REGISTER.LATCH.*}]
if {[llength $latches] > 0} {
  puts "BUILD WARNING: [llength $latches] latch(es) inferred: $latches"
} else {
  puts "BUILD: no latches"
}

# ---- implementation + bitstream
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
  error "BUILD FAILED in implementation: see $proj_dir/$name.runs/impl_1/runme.log"
}

# ---- copy results
set out_dir [file join $root bit]
file mkdir $out_dir
open_run impl_1
report_utilization    -file [file join $out_dir ${name}_util.rpt]
report_timing_summary -file [file join $out_dir ${name}_timing.rpt]
report_drc            -file [file join $out_dir ${name}_drc.rpt]
set bit_src [file join $proj_dir $name.runs impl_1 $top.bit]
set bit_dst [file join $out_dir $name.bit]
file copy -force $bit_src $bit_dst

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
puts "BUILD OK: $bit_dst"
puts "BUILD: worst setup slack = $wns ns (must be >= 0)"
puts "BUILD: next -> Open Hardware Manager -> Open Target -> Auto Connect -> Program Device -> $bit_dst"
