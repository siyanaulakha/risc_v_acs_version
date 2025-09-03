# board.sdc
create_clock -name sys_clk -period 20.000 [get_ports {clk}]   ;# 50 MHz
set_false_path -from [get_ports {reset}]
