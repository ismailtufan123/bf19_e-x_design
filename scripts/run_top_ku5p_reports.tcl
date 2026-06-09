#===============================================================================
# run_top_ku5p_reports.tcl
#-------------------------------------------------------------------------------
# Non-project Vivado flow for bf19_exp on a Kintex UltraScale+ KU5P FPGA.
#
# Optional arguments:
#   vivado -mode batch -source scripts/run_top_ku5p_reports.tcl -tclargs <part>
#===============================================================================

set script_dir [file dirname [file normalize [info script]]]
set root_dir   [file normalize [file join $script_dir ".."]]

if {![file exists [file join $root_dir "rtl" "bf19_exp.sv"]]} {
    set root_dir [file normalize [pwd]]
}
if {![file exists [file join $root_dir "rtl" "bf19_exp.sv"]]} {
    set root_dir "C:/Users/erays/Desktop/bf19_e-x_design"
}
if {![file exists [file join $root_dir "rtl" "bf19_exp.sv"]]} {
    error "Could not locate the bf19_e-x_design repository root."
}

set report_dir [file join $root_dir "reports" "ku5p_top"]
file mkdir $report_dir

set period_ns 33.333
set candidates [get_parts -quiet xcku5p*]
if {[llength $candidates] == 0} {
    error "No KU5P parts were found in the Vivado installation."
}
set part_name [lindex $candidates 0]

if {[llength $argv] >= 1} {
    set part_name [lindex $argv 0]
}
puts "INFO: Using part $part_name"
puts "INFO: Using virtual-clock period $period_ns ns"

read_verilog -sv [file join $root_dir "pkg" "bf19_pkg.sv"]
read_verilog -sv [file join $root_dir "rtl" "special_case_detector.sv"]
read_verilog -sv [file join $root_dir "rtl" "range_split.sv"]
read_verilog -sv [file join $root_dir "rtl" "output_packer.sv"]
read_verilog -sv [file join $root_dir "rtl" "bf19_multiplier.sv"]
read_verilog -sv [file join $root_dir "rtl" "bf19_adder.sv"]
read_verilog -sv [file join $root_dir "rtl" "bf19_exp.sv"]
read_xdc [file join $root_dir "constraints" "bf19_exp_virtual_clock.xdc"]

set_property part $part_name [current_project]
synth_design -top bf19_exp -part $part_name -flatten_hierarchy rebuilt

opt_design
place_design
phys_opt_design
route_design

set util_file [file join $report_dir "utilization_routed.rpt"]
report_utilization -file $util_file
report_timing_summary -delay_type max -max_paths 20 -file [file join $report_dir "timing_summary_routed.rpt"]
report_timing -delay_type max -max_paths 10 -sort_by slack \
    -from [get_ports {x[*]}] -to [get_ports {result[*]}] \
    -file [file join $report_dir "critical_paths_routed.rpt"]

set paths [get_timing_paths -max_paths 1 -from [get_ports {x[*]}] -to [get_ports {result[*]}]]
set summary_file [file join $report_dir "summary.md"]
set fh [open $summary_file "w"]
puts $fh "# KU5P Top Implementation Summary"
puts $fh ""
puts $fh "| Item | Value |"
puts $fh "|---|---:|"
puts $fh "| Part | $part_name |"
puts $fh "| Constraint period | $period_ns ns |"

if {[llength $paths] > 0} {
    set path [lindex $paths 0]
    set slack [get_property SLACK $path]
    set requirement [get_property REQUIREMENT $path]
    set logic_levels [get_property LOGIC_LEVELS $path]
    set achieved_period [expr {$requirement - $slack}]
    set fmax_mhz [expr {1000.0 / $achieved_period}]

    puts $fh [format "| Routed WNS | %.3f ns |" $slack]
    puts $fh [format "| Estimated min period | %.3f ns |" $achieved_period]
    puts $fh [format "| Estimated max frequency | %.2f MHz |" $fmax_mhz]
    puts $fh "| Critical path logic levels | $logic_levels |"
} else {
    puts $fh "| Routed WNS | N/A |"
    puts $fh "| Estimated min period | N/A |"
    puts $fh "| Estimated max frequency | N/A |"
    puts $fh "| Critical path logic levels | N/A |"
}

set util_text ""
if {[file exists $util_file]} {
    set ufh [open $util_file "r"]
    set util_text [read $ufh]
    close $ufh
}

proc emit_util_row {fh util_text label pattern} {
    foreach line [split $util_text "\n"] {
        if {[regexp $pattern $line -> used available util]} {
            puts $fh "| $label | $used | $available | $util% |"
            return
        }
    }
    puts $fh "| $label | N/A | N/A | N/A |"
}

puts $fh ""
puts $fh "## Routed Utilization"
puts $fh ""
puts $fh "| Resource | Used | Available | Utilization |"
puts $fh "|---|---:|---:|---:|"
emit_util_row $fh $util_text "CLB LUTs" {^\|\s*CLB LUTs\s*\|\s*([0-9]+)\s*\|\s*[0-9]+\s*\|\s*[0-9]+\s*\|\s*([0-9]+)\s*\|\s*([0-9.]+)\s*\|}
emit_util_row $fh $util_text "CLB Registers" {^\|\s*CLB Registers\s*\|\s*([0-9]+)\s*\|\s*[0-9]+\s*\|\s*[0-9]+\s*\|\s*([0-9]+)\s*\|\s*([0-9.]+)\s*\|}
emit_util_row $fh $util_text "CARRY8" {^\|\s*CARRY8\s*\|\s*([0-9]+)\s*\|\s*[0-9]+\s*\|\s*[0-9]+\s*\|\s*([0-9]+)\s*\|\s*([0-9.]+)\s*\|}
emit_util_row $fh $util_text "DSPs" {^\|\s*DSPs\s*\|\s*([0-9]+)\s*\|\s*[0-9]+\s*\|\s*[0-9]+\s*\|\s*([0-9]+)\s*\|\s*([0-9.]+)\s*\|}
emit_util_row $fh $util_text "Block RAM Tile" {^\|\s*Block RAM Tile\s*\|\s*([0-9]+)\s*\|\s*[0-9]+\s*\|\s*[0-9]+\s*\|\s*([0-9]+)\s*\|\s*([0-9.]+)\s*\|}

close $fh
puts "INFO: Reports written to $report_dir"
