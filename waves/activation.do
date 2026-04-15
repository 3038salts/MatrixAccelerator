onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate -radix unsigned /tb_activation/control
add wave -noupdate /tb_activation/preactivation
add wave -noupdate /tb_activation/activations
add wave -noupdate -radix binary /tb_activation/inf
add wave -noupdate -radix binary /tb_activation/nan
add wave -noupdate -radix unsigned /tb_activation/i
add wave -noupdate -radix unsigned /tb_activation/j
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {11246 ps} 0}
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
WaveRestoreZoom {0 ps} {42 ns}
