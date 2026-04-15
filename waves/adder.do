onerror {resume}
quietly WaveActivateNextPane {} 0
add wave -noupdate /tb_adder/partial_sum
add wave -noupdate /tb_adder/preresult
add wave -noupdate /tb_adder/next_result
add wave -noupdate -radix unsigned /tb_adder/i
add wave -noupdate -radix unsigned /tb_adder/j
TreeUpdate [SetDefaultTree]
WaveRestoreCursors {{Cursor 1} {166996 ps} 0}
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
WaveRestoreZoom {0 ps} {220500 ps}
