onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate -radix binary /tb_skew_buf/clk
add wave -noupdate -radix binary /tb_skew_buf/n_rst
add wave -noupdate -radix binary /tb_skew_buf/load_weights
add wave -noupdate /tb_skew_buf/inputs
add wave -noupdate /tb_skew_buf/stag_inputs
add wave -noupdate -radix unsigned /tb_skew_buf/j
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {34209 ps} 0}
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
WaveRestoreZoom {0 ps} {283500 ps}
