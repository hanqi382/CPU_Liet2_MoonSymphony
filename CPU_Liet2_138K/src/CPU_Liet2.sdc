//Copyright (C)2014-2026 GOWIN Semiconductor Corporation.
//All rights reserved.
//File Title: Timing Constraints file
//Tool Version: V1.9.11.02 (64-bit)
//Created Time: 2026-10-15 00:58:32

// === DDR3 clocks (hierarchy: CPU_Liet2_Top -> u_ddr3_subsys -> u_ddr3) ===
create_clock -name clk100 -period 10 -waveform {0 5} [get_nets {u_ddr3_subsys/clk100M}]
create_clock -name clk_x1 -period 10 -waveform {0 5} [get_pins {u_ddr3_subsys/u_ddr3/gw3_top/u_ddr_phy_top/fclkdiv/CLKOUT}]
create_clock -name mem400 -period 2.5 -waveform {0 1.25} [get_nets {u_ddr3_subsys/memory_clk}]
set_clock_groups -asynchronous -group [get_clocks {clk100}] -group [get_clocks {clk_x1}]
set_clock_groups -asynchronous -group [get_clocks {clk_x1}] -group [get_clocks {mem400}]
set_clock_groups -asynchronous -group [get_clocks {clk100}] -group [get_clocks {mem400}]
