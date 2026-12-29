set script_dir [file dirname [file normalize [info script]]]
set project_root [file normalize [file join $script_dir ".."]]
cd $project_root

set po 2
set ro 2
if {[info exists ::env(PLACE_OPT)]} { set po $::env(PLACE_OPT) }
if {[info exists ::env(ROUTE_OPT)]} { set ro $::env(ROUTE_OPT) }

set_device -name GW2AR-18C GW2AR-LV18QN88C8/I7
add_file -type verilog "rtl/gpu_pll.v"
add_file -type verilog "rtl/reset_controller.v"
add_file -type verilog "rtl/pixel_enable.v"
add_file -type verilog "rtl/vga_timing_640x480.v"
add_file -type verilog "rtl/sdram_ctrl.v"
add_file -type verilog "rtl/sdram_framebuffer_scanout.v"
add_file -type verilog "rtl/font_rom_8x16.v"
add_file -type verilog "rtl/text_test_screen.v"
add_file -type verilog "rtl/text_vram.v"
add_file -type verilog "rtl/host_bus_interface.v"
add_file -type verilog "rtl/gfx_command_fifo.v"
add_file -type verilog "rtl/div32_16.v"
add_file -type verilog "rtl/raycast_col.v"
add_file -type verilog "rtl/voxel_frame4.v"
add_file -type verilog "rtl/triangle.v"
add_file -type verilog "rtl/mesh.v"
add_file -type verilog "rtl/blit_engine.v"
add_file -type verilog "rtl/hw_cursor.v"
add_file -type verilog "rtl/text_mode_renderer.v"
add_file -type verilog "rtl/unified_hdmi.v"
add_file -type verilog "rtl/z80_gpu_unified_top.v"
add_file -type verilog "rtl/sd_spi.v"
add_file -type verilog "rtl/unified_card.v"
add_file -type verilog "rtl/fat32_lookup.v"
add_file -type verilog "rtl/i2s_tx.v"
add_file -type verilog "rtl/mini_psg.v"
add_file -type verilog "rtl/unified_media.v"
add_file -type cst "constraints/tang_nano_20k_all.cst"
add_file -type sdc "constraints/tang_nano_20k_gpu_hdmi.sdc"
set_option -top_module z80_gpu_unified_top
set_option -output_base_name z80_gpu_unified
set_option -verilog_std v2001
set_option -use_sspi_as_gpio 1
set_option -place_option $po
set_option -route_option $ro
run all
