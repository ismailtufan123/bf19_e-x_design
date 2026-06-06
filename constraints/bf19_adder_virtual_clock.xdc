#===============================================================================
# bf19_adder_virtual_clock.xdc
#-------------------------------------------------------------------------------
# Standalone timing constraints for the combinational bf19_adder block.
#
# Usage:
#   1. Set bf19_adder as the synthesis/implementation top.
#   2. Add this XDC file to the constraint set.
#   3. Run synthesis/implementation, then check report_timing / report_timing_summary.
#
# The virtual clock models the outside pipeline stage clock. Input and output
# delays reserve time for logic outside this block, so the remaining budget is
# used by bf19_adder input-to-output paths.
#===============================================================================

# Adjust this period to the target clock frequency.
# 10.000 ns = 100 MHz.
create_clock -name vclk_bf19_adder -period 10.000

# Example IO budgets relative to the virtual clock.
# Available internal combinational budget is approximately:
#   period - input_delay_max - output_delay_max
# With the defaults below: 10.000 - 1.000 - 1.000 = 8.000 ns.
set_input_delay  -clock vclk_bf19_adder -max 1.000 [get_ports {a[*] b[*]}]
set_input_delay  -clock vclk_bf19_adder -min 0.000 [get_ports {a[*] b[*]}]
set_output_delay -clock vclk_bf19_adder -max 1.000 [get_ports {result[*]}]
set_output_delay -clock vclk_bf19_adder -min 0.000 [get_ports {result[*]}]

# Keep the report focused on real input-to-output combinational paths.
set_max_delay 8.000 -from [get_ports {a[*] b[*]}] -to [get_ports {result[*]}]
