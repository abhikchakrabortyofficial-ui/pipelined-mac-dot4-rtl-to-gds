create_clock -name clk -period 4.0 [get_ports clk]
set_clock_uncertainty 0.25 [get_clocks clk]
set_clock_transition 0.15 [get_clocks clk]
set_input_delay -max 0.0 -clock clk [get_ports {A[*] B[*] enable reset}]
set_input_delay -min 0.4 -clock clk [get_ports {A[*] B[*] enable reset}]
set_output_delay 0.0 -clock clk [get_ports {Y[*]}]
set_load 0.033442 [all_outputs]
set_timing_derate -early 0.95
set_timing_derate -late 1.05
