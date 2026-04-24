onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate -radix binary /tb_ahb_accelerator/clk
add wave -noupdate -radix binary /tb_ahb_accelerator/n_rst
add wave -noupdate -radix binary /tb_ahb_accelerator/hsel
add wave -noupdate -radix hexadecimal /tb_ahb_accelerator/haddr
add wave -noupdate -radix unsigned /tb_ahb_accelerator/hsize
add wave -noupdate -radix unsigned /tb_ahb_accelerator/htrans
add wave -noupdate -radix unsigned /tb_ahb_accelerator/hburst
add wave -noupdate -radix binary /tb_ahb_accelerator/hwrite
add wave -noupdate -radix hexadecimal /tb_ahb_accelerator/hwdata
add wave -noupdate -radix hexadecimal /tb_ahb_accelerator/hrdata
add wave -noupdate -radix binary /tb_ahb_accelerator/hresp
add wave -noupdate -radix binary /tb_ahb_accelerator/hready
add wave -noupdate -radix unsigned /tb_ahb_accelerator/i
add wave -noupdate -divider FSM
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/curr_state
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/clk
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/n_rst
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/busy
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/weights_done
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/inference_done
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/outputs_unread
add wave -noupdate -divider Weights
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/weight_written
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/weight_ptr
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/load_weights
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/load_weights_sys
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/load_weights_rise
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/row_counter
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/data_buffer
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sys_inputs
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/load_weights_sys
add wave -noupdate -divider {Input Path}
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/input_written
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/input_ptr
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/start_inference
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/start_inference_rise
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/row_counter
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sys_inputs
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/load_weights_sys
add wave -noupdate -divider {Drain & Capture}
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/curr_state
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/drain_counter
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/out_idx
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/corrected_activations
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/output_buffer
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/accel_output
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/output_rd_ptr
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/saved_input_ptr
add wave -noupdate -divider {Streaming Bonus}
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/curr_state
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_rd_ptr
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/stream_mode
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/prefetch_reg
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/row_counter
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sys_inputs
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_w_lo_we
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_w_lo_re
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_i_lo_we
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_i_lo_re
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_w_lo_state
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_i_lo_state
add wave -noupdate -divider SRAM
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_w_lo_addr
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_w_lo_addr
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_i_lo_addr
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_w_lo_we
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_w_lo_re
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_i_lo_we
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_w_lo_wdata
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_i_lo_wdata
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_w_lo_rdata
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_i_lo_rdata
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_w_lo_state
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/sram_i_lo_state
add wave -noupdate -divider Errors
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/buf_occ_err
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/overrun_err
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/busy_blocked_err
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/weight_ptr
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/input_ptr
add wave -noupdate /tb_ahb_accelerator/DUT/ctrl/outputs_unread
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {17435250 ps} 0} {{Cursor 2} {3778183 ps} 0}
quietly wave cursor active 2
configure wave -namecolwidth 150
configure wave -valuecolwidth 100
configure wave -justifyvalue left
configure wave -signalnamewidth 1
configure wave -snapdistance 10
configure wave -datasetprefix 0
configure wave -rowmargin 4
configure wave -childrowmargin 2
configure wave -gridoffset 0
configure wave -gridperiod 1
configure wave -griddelta 40
configure wave -timeline 0
configure wave -timelineunits ps
update
WaveRestoreZoom {0 ps} {21829500 ps}
