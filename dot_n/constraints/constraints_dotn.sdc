current_design dot_n
create_clock -name clk -period 4.0 [get_ports clk]
set_clock_uncertainty 0.2 [get_clocks clk]
set_input_delay 1.0 -clock clk [get_ports {reset enable A[*] B[*]}]
set_output_delay 1.0 -clock clk [get_ports {Y[*]}]
