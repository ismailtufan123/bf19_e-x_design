#===============================================================================
# bf19_exp_virtual_clock.xdc
#-------------------------------------------------------------------------------
# Standalone timing constraints for the fully combinational bf19_exp top block.
#
# Usage:
#   1. Set bf19_exp as the synthesis/implementation top.
#   2. Add this XDC file to the constraint set.
#   3. Run synthesis/implementation, then check report_timing_summary.
#
# The virtual clock models external pipeline registers around this block. With
# zero IO delay, the full clock period is assigned to the input-to-output logic
# path through bf19_exp.
#===============================================================================

# Adjust this period to the target clock frequency.
# 33.333 ns is approximately 30 MHz.
create_clock -name vclk_bf19_exp -period 33.333

# External pipeline-register model with no extra IO timing budget reserved.
set_input_delay  -clock vclk_bf19_exp -max 0.000 [get_ports {x[*]}]
set_input_delay  -clock vclk_bf19_exp -min 0.000 [get_ports {x[*]}]
set_output_delay -clock vclk_bf19_exp -max 0.000 [get_ports {result[*]}]
set_output_delay -clock vclk_bf19_exp -min 0.000 [get_ports {result[*]}]

# Constrain the real combinational path through the top-level block.
set_max_delay 33.333 -from [get_ports {x[*]}] -to [get_ports {result[*]}]
