onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate /tb_ahb_subordinate_accel/clk
add wave -noupdate /tb_ahb_subordinate_accel/n_rst
add wave -noupdate /tb_ahb_subordinate_accel/hsel
add wave -noupdate /tb_ahb_subordinate_accel/haddr
add wave -noupdate /tb_ahb_subordinate_accel/hsize
add wave -noupdate /tb_ahb_subordinate_accel/hburst
add wave -noupdate /tb_ahb_subordinate_accel/htrans
add wave -noupdate /tb_ahb_subordinate_accel/hwrite
add wave -noupdate /tb_ahb_subordinate_accel/hwdata
add wave -noupdate /tb_ahb_subordinate_accel/hrdata
add wave -noupdate /tb_ahb_subordinate_accel/hresp
add wave -noupdate /tb_ahb_subordinate_accel/hready
add wave -noupdate /tb_ahb_subordinate_accel/busy
add wave -noupdate /tb_ahb_subordinate_accel/inference_done
add wave -noupdate /tb_ahb_subordinate_accel/weights_done
add wave -noupdate /tb_ahb_subordinate_accel/buffer_occ_err
add wave -noupdate /tb_ahb_subordinate_accel/infnan
add wave -noupdate /tb_ahb_subordinate_accel/accel_output
add wave -noupdate /tb_ahb_subordinate_accel/weight_val
add wave -noupdate /tb_ahb_subordinate_accel/input_val
add wave -noupdate /tb_ahb_subordinate_accel/bias_val
add wave -noupdate /tb_ahb_subordinate_accel/activation_mode
add wave -noupdate /tb_ahb_subordinate_accel/start_inference
add wave -noupdate /tb_ahb_subordinate_accel/load_weights
add wave -noupdate /tb_ahb_subordinate_accel/output_ready
add wave -noupdate /tb_ahb_subordinate_accel/tests_passed
add wave -noupdate /tb_ahb_subordinate_accel/tests_failed
add wave -noupdate /tb_ahb_subordinate_accel/rd_data
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {0 ps} 0}
quietly wave cursor active 0
configure wave -namecolwidth 150
configure wave -valuecolwidth 100
configure wave -justifyvalue left
configure wave -signalnamewidth 0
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
WaveRestoreZoom {0 ps} {1 ns}
