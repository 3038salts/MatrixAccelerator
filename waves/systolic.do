onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate -radix binary /tb_systolic/clk
add wave -noupdate -radix binary /tb_systolic/n_rst
add wave -noupdate -radix binary /tb_systolic/load_weights
add wave -noupdate /tb_systolic/inputs
add wave -noupdate /tb_systolic/bias
add wave -noupdate /tb_systolic/corrected_activations
add wave -noupdate -radix binary /tb_systolic/activation_mode
add wave -noupdate -radix binary /tb_systolic/infnan
add wave -noupdate -radix unsigned /tb_systolic/i
add wave -noupdate -radix unsigned /tb_systolic/j
add wave -noupdate /tb_systolic/DUT/stag_inputs
add wave -noupdate -expand /tb_systolic/DUT/data
add wave -noupdate /tb_systolic/DUT/partial_sum_out
add wave -noupdate /tb_systolic/DUT/skewer/inputs
add wave -noupdate /tb_systolic/DUT/skewer/stag_inputs
add wave -noupdate /tb_systolic/DUT/skewer/bypass
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {38800 ps} 0}
quietly wave cursor active 1
configure wave -namecolwidth 150
configure wave -valuecolwidth 155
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
WaveRestoreZoom {33826 ps} {48770 ps}
