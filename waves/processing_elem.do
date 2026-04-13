onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate -radix binary /tb_processing_elem/clk
add wave -noupdate -radix binary /tb_processing_elem/n_rst
add wave -noupdate -radix binary /tb_processing_elem/load_weights
add wave -noupdate /tb_processing_elem/data
add wave -noupdate /tb_processing_elem/partial_sum
add wave -noupdate /tb_processing_elem/data_out
add wave -noupdate /tb_processing_elem/result
add wave -noupdate -radix unsigned /tb_processing_elem/i
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {62591 ps} 0}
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
WaveRestoreZoom {40100 ps} {82100 ps}
