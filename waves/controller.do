onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate /tb_controller/clk
add wave -noupdate /tb_controller/n_rst
add wave -noupdate -divider Inputs
add wave -noupdate /tb_controller/weight_val
add wave -noupdate /tb_controller/input_val
add wave -noupdate /tb_controller/bias_val
add wave -noupdate /tb_controller/activation_mode
add wave -noupdate /tb_controller/output_read
add wave -noupdate /tb_controller/corrected_activations
add wave -noupdate /tb_controller/weight_written
add wave -noupdate /tb_controller/input_written
add wave -noupdate /tb_controller/load_weights
add wave -noupdate /tb_controller/start_inference
add wave -noupdate -divider Outputs
add wave -noupdate /tb_controller/busy
add wave -noupdate /tb_controller/weights_done
add wave -noupdate /tb_controller/inference_done
add wave -noupdate /tb_controller/accel_output
add wave -noupdate /tb_controller/buf_occ_err
add wave -noupdate /tb_controller/overrun_err
add wave -noupdate /tb_controller/outputs_unread
add wave -noupdate /tb_controller/busy_blocked_err
add wave -noupdate /tb_controller/sys_inputs
add wave -noupdate /tb_controller/load_weights_sys
add wave -noupdate /tb_controller/sys_bias
add wave -noupdate /tb_controller/sys_act_mode
add wave -noupdate /tb_controller/cycle_count
add wave -noupdate -divider {FSM & Pointers}
add wave -noupdate /tb_controller/DUT/curr_state
add wave -noupdate /tb_controller/DUT/weight_ptr
add wave -noupdate /tb_controller/DUT/input_ptr
add wave -noupdate /tb_controller/DUT/row_counter
add wave -noupdate /tb_controller/DUT/drain_counter
add wave -noupdate /tb_controller/DUT/out_idx
add wave -noupdate /tb_controller/DUT/output_rd_ptr
add wave -noupdate -divider SRAM
add wave -noupdate /tb_controller/DUT/sram_w_lo_state
add wave -noupdate /tb_controller/DUT/sram_i_lo_state
add wave -noupdate /tb_controller/DUT/sram_w_lo_re
add wave -noupdate /tb_controller/DUT/sram_i_lo_we
add wave -noupdate /tb_controller/DUT/sram_i_lo_re
add wave -noupdate /tb_controller/DUT/sram_i_lo_we
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {3610098 ps} 0}
quietly wave cursor active 1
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
WaveRestoreZoom {0 ps} {15282750 ps}
