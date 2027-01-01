# Baseline timing constraints for the synchronous 8-bit ALU.
# Assumptions: 10 ns clock; 2 ns external input/output budget;
# 0.2 ns clock uncertainty; 0.1 ns input transition; 5 fF output load.
# Adjust these assumptions if your instructor/system-level interface specifies others.

create_clock -name core_clk -period 10.000 [get_ports clk]
set_clock_uncertainty 0.200 [get_clocks core_clk]
set_clock_transition 0.100 [get_clocks core_clk]

set_input_delay 2.000 -clock core_clk [get_ports {A[*] B[*] Sel[*] enable reset}]
set_output_delay 2.000 -clock core_clk [get_ports {Result[*] Z C N V}]

set_input_transition 0.100 [get_ports {A[*] B[*] Sel[*] enable reset}]
set_load 0.005 [get_ports {Result[*] Z C N V}]
