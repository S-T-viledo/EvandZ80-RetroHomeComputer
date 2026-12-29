# 单板生产顶层 (GPU + HDMI) 时序约束。
# 双时钟结构同生产 VGA 版；HDMI 前端额外由 CLKDIV 产生 25.2 MHz 像素时钟。
create_clock -name clk_27m -period 37.037 -waveform {0 18.5185} [get_ports {clk_27m}]

create_generated_clock -name g126 -source [get_ports {clk_27m}] -multiply_by 14 -divide_by 3 [get_pins {pll/pll_inst/CLKOUT}]
create_generated_clock -name g63 -source [get_ports {clk_27m}] -multiply_by 7 -divide_by 3 [get_pins {pll/pll_inst/CLKOUTD}]

# 25.2 MHz 像素时钟来自 TMDS 前端的 CLKDIV (126 / 5)
create_generated_clock -name pclk -source [get_pins {pll/pll_inst/CLKOUT}] -divide_by 5 [get_pins {hdmi/u_div/CLKOUT}]

set_clock_groups -asynchronous -group [get_clocks {g126}] -group [get_clocks {g63}]

set_false_path -to [get_ports {O_sdram_clk}]

# OSER10 RESET 异步（释放已由 reset_controller 同步），豁免建立/保持分析。
set_false_path -to [get_pins {hdmi/oser_clk/RESET}]
set_false_path -to [get_pins {hdmi/oser_b/RESET}]
set_false_path -to [get_pins {hdmi/oser_g/RESET}]
set_false_path -to [get_pins {hdmi/oser_r/RESET}]
