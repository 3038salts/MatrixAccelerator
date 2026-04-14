proc synthesize_design {} {
    ### configure the design requirements ###
    set_max_delay 7 -from "processing_elements_row[7].processing_elements_column[0].genblk1.pe/result_reg[10]" -to "infnan[0]"
    # set_max_area <area>
    # set_max_total_power <power> mW
    # create_clock clk -name clk -period <clock period in ns>

    ### compile the design into the standard cell library ###
    compile -map_effort medium
}
