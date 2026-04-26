`timescale 1ns / 10ps

module controller (
    input logic clk,
    input logic n_rst,
    input logic [63:0] weight_val, input_val, bias_val,
    input logic [1:0] activation_mode,
    input logic weight_written, input_written, load_weights, start_inference,
    input logic output_read,
    input logic [63:0] corrected_activations,
    output logic busy,
    output logic weights_done,
    output logic inference_done,
    output logic [63:0] accel_output,
    output logic buf_occ_err, overrun_err, outputs_unread, busy_blocked_err,
    output logic [63:0] sys_inputs,
    output logic load_weights_sys,
    output logic [63:0] sys_bias,
    output logic [2:0] sys_act_mode
);

    typedef enum logic [4:0] {
        IDLE,
        WR_W,
        WR_W_WAIT,
        WR_I,
        WR_I_WAIT,
        PRE_W,
        PRE_W_WAIT,
        PRE_W_STORE,
        SHIFT_W,
        W_DONE,
        FEED_I,
        STREAM_PRIME1,
        STREAM_PRIME2,
        STREAM_FEED,
        PRE_DRAIN,
        CAPTURE,
        STREAM_CAP,
        DONE,
        OUT_RD,
        OUT_RD_WAIT
    } state_t;

    state_t curr_state, next_state;

    // Edge detection
    logic load_weights_prev;
    logic start_inference_prev;
    logic load_weights_rise, start_inference_rise;

    // Counters
    logic [3:0] weight_ptr;
    logic [3:0] next_weight_ptr;
    logic [7:0] input_ptr;
    logic [7:0] next_input_ptr;
    logic [7:0] row_counter, next_row_counter;
    logic [4:0] drain_counter, next_drain_counter;
    logic [7:0] out_idx, next_out_idx, output_rd_ptr, next_output_rd_ptr;
    logic next_outputs_unread, overrun_err_reg;
    logic [7:0] saved_input_ptr, next_saved_input_ptr;

    // Buffers
    logic [63:0] data_buffer[0:7], next_data_buffer[0:7];
    logic [63:0] output_buffer[0:7], next_output_buffer[0:7];

    // Stream
    logic [63:0] prefetch_reg, next_prefetch_reg;
    logic [7:0] sram_rd_ptr, next_sram_rd_ptr;
    logic stream_mode, large_output;

    // SRAM
    logic [9:0] sram_w_lo_addr, sram_w_hi_addr, sram_i_lo_addr, sram_i_hi_addr;
    logic sram_w_lo_we;
    logic sram_w_hi_we, sram_w_lo_re, sram_w_hi_re;
    logic sram_i_lo_we, sram_i_hi_we, sram_i_lo_re, sram_i_hi_re;
    logic [31:0] sram_w_lo_wdata, sram_w_hi_wdata, sram_i_lo_wdata, sram_i_hi_wdata;
    logic [31:0] sram_w_lo_rdata, sram_w_hi_rdata, sram_i_lo_rdata, sram_i_hi_rdata;
    logic [1:0] sram_w_lo_state, sram_w_hi_state, sram_i_lo_state, sram_i_hi_state;

    integer i, j, k;

    assign sys_bias = bias_val;
    assign load_weights_rise = load_weights & ~ load_weights_prev;
    assign start_inference_rise = start_inference & ~start_inference_prev;
    assign stream_mode = (input_ptr > 8'd8);
    assign sys_act_mode = {1'b0, activation_mode};

    // Output mux
    assign accel_output = (saved_input_ptr > 8'd8) ? prefetch_reg : output_buffer[output_rd_ptr[2:0]];

    // Instantiate SRAM
    sram1024x32_wrapper SRAM_W_LO (.clk(clk), .n_rst(n_rst), .address(sram_w_lo_addr), .read_enable(sram_w_lo_re), .write_enable(sram_w_lo_we), .write_data(sram_w_lo_wdata), .read_data(sram_w_lo_rdata), .sram_state(sram_w_lo_state));
    sram1024x32_wrapper SRAM_W_HI (.clk(clk), .n_rst(n_rst), .address(sram_w_hi_addr), .read_enable(sram_w_hi_re), .write_enable(sram_w_hi_we), .write_data(sram_w_hi_wdata), .read_data(sram_w_hi_rdata), .sram_state(sram_w_hi_state));
    sram1024x32_wrapper SRAM_I_LO (.clk(clk), .n_rst(n_rst), .address(sram_i_lo_addr), .read_enable(sram_i_lo_re), .write_enable(sram_i_lo_we), .write_data(sram_i_lo_wdata), .read_data(sram_i_lo_rdata), .sram_state(sram_i_lo_state));
    sram1024x32_wrapper SRAM_I_HI (.clk(clk), .n_rst(n_rst), .address(sram_i_hi_addr), .read_enable(sram_i_hi_re), .write_enable(sram_i_hi_we), .write_data(sram_i_hi_wdata), .read_data(sram_i_hi_rdata), .sram_state(sram_i_hi_state));

    always_ff @(posedge clk, negedge n_rst) begin

        if(!n_rst) begin
            curr_state <= IDLE;
            load_weights_prev <= 0;
            start_inference_prev <= 0;
            weight_ptr <= 0;
            row_counter <= 0;
            input_ptr <= 0;
            drain_counter <= 0;
            output_rd_ptr <= 0;
            saved_input_ptr <= 0;
            out_idx <= 0;
            outputs_unread <= 0;
            sram_rd_ptr <= 0;
            prefetch_reg <= 0;
            overrun_err_reg <= 0;

            for (j = 0; j < 8; j++) begin
                data_buffer[j] <= 0;
                output_buffer[j] <= 0;
            end

        end else begin
            curr_state <= next_state;
            start_inference_prev <= start_inference;
            load_weights_prev <= load_weights;
            weight_ptr <= next_weight_ptr;
            row_counter <= next_row_counter;
            input_ptr <= next_input_ptr;
            drain_counter <= next_drain_counter;
            out_idx <= next_out_idx;
            outputs_unread <= next_outputs_unread;
            output_rd_ptr <= next_output_rd_ptr;
            saved_input_ptr <= next_saved_input_ptr;
            sram_rd_ptr <= next_sram_rd_ptr;
            prefetch_reg <= next_prefetch_reg;

            for (i = 0; i < 8; i++) begin
                data_buffer[i] <= next_data_buffer[i];
                output_buffer[i] <= next_output_buffer[i];
            end
        end
    end


    always_comb begin
        next_state = curr_state;

        case (curr_state)
            IDLE: begin
                if (weight_written) next_state = WR_W;
                else if (input_written) next_state = WR_I;
                else if (load_weights_rise) next_state = PRE_W;
                else if (start_inference_rise) begin
                    if (stream_mode) next_state = STREAM_PRIME1;
                    else next_state = FEED_I;
                end
                else if (output_read && saved_input_ptr > 8'd8) next_state = OUT_RD;
            end

            WR_W: begin
                next_state = WR_W_WAIT;
            end

            WR_W_WAIT: begin
                if (sram_w_lo_state != 2'd1) next_state = IDLE;
            end

            WR_I: begin
                next_state = WR_I_WAIT;
            end

            WR_I_WAIT: begin
                if (input_ptr[0] == 1'b0) begin
                    if (sram_i_lo_state != 2'd1) next_state = IDLE;
                end else begin
                    if (sram_w_lo_state != 2'd1) next_state = IDLE;
                end
            end

            PRE_W: next_state = PRE_W_WAIT;

            PRE_W_WAIT: begin
                if (sram_w_lo_state == 2'd2) next_state = PRE_W_STORE;
            end

            PRE_W_STORE: begin
                if (row_counter == {4'd0, weight_ptr} - 8'd1) next_state = SHIFT_W;
                else next_state = PRE_W;
            end

            SHIFT_W: begin
                if (row_counter == {4'd0, weight_ptr} - 8'd1) next_state = W_DONE;
            end

            W_DONE: next_state = IDLE;

            FEED_I: begin
                if (row_counter == input_ptr - 8'd1) next_state = PRE_DRAIN;
            end

            STREAM_PRIME1: begin
                next_state = STREAM_PRIME2;
            end

            STREAM_PRIME2: begin
                if (sram_i_lo_state == 2'd2 || sram_w_lo_state == 2'd2) next_state = STREAM_FEED;
            end

            STREAM_FEED: begin
                if (row_counter == input_ptr - 8'd1) next_state = PRE_DRAIN;
            end

            PRE_DRAIN: begin
                if (drain_counter == 5'd0) begin
                    if (saved_input_ptr > 8'd8) next_state = STREAM_CAP;
                    else next_state = CAPTURE;
                end
            end

            CAPTURE: begin
                if (out_idx == saved_input_ptr - 8'd1) next_state = DONE;
            end

            STREAM_CAP: begin
                if (out_idx == saved_input_ptr - 8'd1) next_state = DONE;
            end

            OUT_RD: begin
                next_state = OUT_RD_WAIT;
            end

            OUT_RD_WAIT: begin
                if (output_rd_ptr[0] == 1'b0) begin
                    if (sram_i_lo_state == 2'd2) next_state = IDLE;
                end else begin
                    if (sram_w_lo_state == 2'd2) next_state = IDLE;
                end
            end

            DONE: begin
                next_state = IDLE;
            end

            default: next_state = IDLE;
        endcase
    
    busy = 1'b0;
    weights_done = 1'b0;
    inference_done = 1'b0;
    sys_inputs = 64'd0;
    load_weights_sys = 1'b0;
    buf_occ_err = 1'b0;
    overrun_err = 1'b0;
    busy_blocked_err = 1'b0;
    sram_w_lo_addr = 10'd0;
    sram_w_lo_we = 0;
    sram_w_hi_we = 0;
    sram_w_lo_re = 0;
    sram_w_lo_wdata = 32'd0;
    sram_w_hi_addr = 10'd0;
    sram_w_hi_re = 0;
    sram_w_hi_wdata = 32'd0;
    sram_i_lo_addr = 10'd0;
    sram_i_lo_we = 0;
    sram_i_lo_re = 0;
    sram_i_lo_wdata = 32'd0;
    sram_i_hi_addr = 10'd0;
    sram_i_hi_we = 0;
    sram_i_hi_re = 0;
    sram_i_hi_wdata = 32'd0;

    next_weight_ptr = weight_ptr;
    next_input_ptr = input_ptr;
    next_row_counter = row_counter;
    next_drain_counter = drain_counter;
    next_output_rd_ptr = output_rd_ptr;
    next_out_idx = out_idx;
    next_outputs_unread = outputs_unread;
    next_saved_input_ptr = saved_input_ptr;
    next_prefetch_reg = prefetch_reg;
    next_sram_rd_ptr = sram_rd_ptr;

    for (k = 0; k < 8; k++) begin
        next_data_buffer[k] = data_buffer[k];
        next_output_buffer[k] = output_buffer[k];
    end

    if (output_read && saved_input_ptr <= 8'd8) begin
            next_output_rd_ptr = output_rd_ptr + 8'd1;
            if (output_rd_ptr == saved_input_ptr - 8'd1) next_outputs_unread = 1'b0;
    end

    // Errors
    if (input_ptr > 8'd128) buf_occ_err = 1'b1;
    if (weight_ptr > 4'd8) buf_occ_err = 1'b1;

    case (curr_state)
        IDLE: begin
            busy = 1'b0;
            next_row_counter = 8'd0;
            next_out_idx = 8'd0;
            if (input_written && input_ptr < 8'd8)
                next_data_buffer[input_ptr[2:0]] = input_val;
        end

        WR_W: begin
            sram_w_lo_we = 1;
            sram_w_lo_addr = {6'd0, weight_ptr};
            sram_w_lo_wdata = weight_val[31:0];
            sram_w_hi_we = 1;
            sram_w_hi_addr = {6'd0, weight_ptr};
            sram_w_hi_wdata = weight_val[63:32];
        end

        WR_W_WAIT: begin
            sram_w_lo_we = 1;
            sram_w_lo_addr = {6'd0, weight_ptr};
            sram_w_lo_wdata = weight_val[31:0];
            sram_w_hi_we = 1;
            sram_w_hi_addr = {6'd0, weight_ptr};
            sram_w_hi_wdata = weight_val[63:32];

            if (sram_w_lo_state != 2'd1) next_weight_ptr = weight_ptr + 4'd1;

        end

        WR_I: begin
            
            if (input_ptr[0] == 1'b0) begin
                sram_i_lo_we = 1;
                sram_i_lo_addr = {3'd0, input_ptr[7:1]};
                sram_i_lo_wdata = input_val[31:0];
                sram_i_hi_we = 1;
                sram_i_hi_addr = {3'd0, input_ptr[7:1]};
                sram_i_hi_wdata = input_val[63:32];
            end
            else begin
                sram_w_lo_we = 1;
                sram_w_lo_addr = {3'd0, input_ptr[7:1]};
                sram_w_lo_wdata = input_val[31:0];
                sram_w_hi_we = 1;
                sram_w_hi_addr = {3'd0, input_ptr[7:1]};
                sram_w_hi_wdata = input_val[63:32];
            end

        end

        WR_I_WAIT: begin
            if (input_ptr[0] == 1'b0) begin
                    sram_i_lo_we = 1;
                    sram_i_lo_addr = {3'd0, input_ptr[7:1]};
                    sram_i_lo_wdata = input_val[31:0];
                    sram_i_hi_we = 1;
                    sram_i_hi_addr = {3'd0, input_ptr[7:1]};
                    sram_i_hi_wdata = input_val[63:32];
                    if (sram_i_lo_state != 2'd1) begin
                        next_input_ptr = input_ptr + 8'd1;
                        if (input_ptr < 8'd8) next_data_buffer[input_ptr[2:0]] = input_val;
                    end
                end else begin
                    sram_w_lo_we = 1;
                    sram_w_lo_addr = {3'd0, input_ptr[7:1]};
                    sram_w_lo_wdata = input_val[31:0];
                    sram_w_hi_we = 1;
                    sram_w_hi_addr = {3'd0, input_ptr[7:1]};
                    sram_w_hi_wdata = input_val[63:32];
                    if (sram_w_lo_state != 2'd1) begin
                        next_input_ptr = input_ptr + 8'd1;
                        if (input_ptr < 8'd8) next_data_buffer[input_ptr[2:0]] = input_val;
                    end
                end
        end

                PRE_W: begin
                    busy = 1;
                    sram_w_lo_re = 1;
                    sram_w_lo_addr = {6'd0, row_counter[3:0]};
                    sram_w_hi_re = 1;
                    sram_w_hi_addr = {6'd0, row_counter[3:0]};
                end

                PRE_W_WAIT: begin
                    busy = 1;
                    sram_w_lo_re = 1;
                    sram_w_lo_addr = {6'd0, row_counter[3:0]};
                    sram_w_hi_re = 1;
                    sram_w_hi_addr = {6'd0, row_counter[3:0]};
                end

                PRE_W_STORE: begin
                    busy = 1;
                    next_data_buffer[row_counter[2:0]] = {sram_w_hi_rdata, sram_w_lo_rdata};
                    if (row_counter == {4'd0, weight_ptr} - 8'd1) next_row_counter = 8'd0;
                    else next_row_counter = row_counter + 8'd1;
                end

                SHIFT_W: begin
                busy = 1; load_weights_sys = 1;
                sys_inputs = {data_buffer[7][(7-row_counter[2:0])*8 +: 8],
                              data_buffer[6][(7-row_counter[2:0])*8 +: 8],
                              data_buffer[5][(7-row_counter[2:0])*8 +: 8],
                              data_buffer[4][(7-row_counter[2:0])*8 +: 8],
                              data_buffer[3][(7-row_counter[2:0])*8 +: 8],
                              data_buffer[2][(7-row_counter[2:0])*8 +: 8],
                              data_buffer[1][(7-row_counter[2:0])*8 +: 8],
                              data_buffer[0][(7-row_counter[2:0])*8 +: 8]};
                next_row_counter = row_counter + 8'd1;
                end

                W_DONE: begin 
                    weights_done = 1;
                    next_weight_ptr = 0;
                    next_row_counter = 0;
                end

                FEED_I: begin
                    busy = 1;
                    load_weights_sys = 0;
                    sys_inputs = data_buffer[row_counter[2:0]];
                    next_row_counter = row_counter + 8'd1;
                    if (row_counter == input_ptr - 8'd1) begin
                        next_drain_counter = 5'd14 - {1'b0, input_ptr[3:0]};
                        next_saved_input_ptr = input_ptr;
                    end
                end

                STREAM_PRIME1: begin
                    busy = 1;
                    sram_i_lo_re = 1;
                    sram_i_lo_addr = 10'd0;
                    sram_i_hi_re = 1;
                    sram_i_hi_addr = 10'd0;
                    next_sram_rd_ptr = 8'd1;
                end

                STREAM_PRIME2: begin
                    busy = 1;
                    sram_i_lo_re = 1;
                    sram_i_lo_addr = 10'd0;
                    sram_i_hi_re = 1;
                    sram_i_hi_addr = 10'd0;
                    sram_w_lo_re = 1;
                    sram_w_lo_addr = 10'd0;
                    sram_w_hi_re = 1;
                    sram_w_hi_addr = 10'd0;
                    next_sram_rd_ptr = 8'd2;
                    if (sram_i_lo_state == 2'd2)
                        next_prefetch_reg = {sram_i_hi_rdata, sram_i_lo_rdata};
                end

                STREAM_FEED: begin
                    busy = 1;
                    load_weights_sys = 0;
                    sys_inputs = prefetch_reg;
                    next_row_counter = row_counter + 8'd1;


                    if (row_counter[0] == 1'b0) begin
                        if (sram_w_lo_state == 2'd2)
                            next_prefetch_reg = {sram_w_hi_rdata, sram_w_lo_rdata};
                    end else begin
                        if (sram_i_lo_state == 2'd2)
                            next_prefetch_reg = {sram_i_hi_rdata, sram_i_lo_rdata};
                    end

                    if (sram_rd_ptr < input_ptr) begin
                        if (sram_rd_ptr[0] == 1'b0) begin
                            sram_i_lo_re = 1;
                            sram_i_lo_addr = {3'd0, sram_rd_ptr[7:1]};
                            sram_i_hi_re = 1;
                            sram_i_hi_addr = {3'd0, sram_rd_ptr[7:1]};
                        end else begin
                            sram_w_lo_re = 1;
                            sram_w_lo_addr = {3'd0, sram_rd_ptr[7:1]};
                            sram_w_hi_re = 1;
                            sram_w_hi_addr = {3'd0, sram_rd_ptr[7:1]};
                        end
                        next_sram_rd_ptr = sram_rd_ptr + 8'd1;
                    end

                    if (row_counter == input_ptr - 8'd1) begin
                        next_drain_counter = 5'd6;
                        next_saved_input_ptr = input_ptr;
                    end
                end

                PRE_DRAIN: begin
                    busy = 1;
                    if (drain_counter != 5'd0) begin
                        next_drain_counter = drain_counter - 5'd1;
                    end
                    next_row_counter = 8'd0;
                end

                CAPTURE: begin
                    busy = 1;
                    next_output_buffer[out_idx[2:0]] = corrected_activations;
                    next_out_idx = out_idx + 8'd1;
                    if (out_idx == saved_input_ptr - 1) begin
                        next_outputs_unread = 1;
                    end
                end


                STREAM_CAP: begin
                    busy = 1;
                    
                    if (out_idx[0] == 1'b0) begin
                        sram_i_lo_we = 1;
                        sram_i_lo_addr = {3'd0, out_idx[7:1]};
                        sram_i_lo_wdata = corrected_activations[31:0];
                        sram_i_hi_we = 1;
                        sram_i_hi_addr = {3'd0, out_idx[7:1]};
                        sram_i_hi_wdata = corrected_activations[63:32];
                    end else begin
                        sram_w_lo_we = 1;
                        sram_w_lo_addr = {3'd0, out_idx[7:1]};
                        sram_w_lo_wdata = corrected_activations[31:0];
                        sram_w_hi_we = 1;
                        sram_w_hi_addr = {3'd0, out_idx[7:1]};
                        sram_w_hi_wdata = corrected_activations[63:32];
                    end
                    
                    next_out_idx = out_idx + 8'd1;

                    if (out_idx == saved_input_ptr - 1) begin
                        next_outputs_unread = 1;
                    end
                end

                OUT_RD: begin
                    busy = 0;
                    if (output_rd_ptr[0] == 1'b0) begin
                        sram_i_lo_re = 1;
                        sram_i_lo_addr = {3'd0, output_rd_ptr[7:1]};
                        sram_i_hi_re = 1;
                        sram_i_hi_addr = {3'd0, output_rd_ptr[7:1]};
                    end else begin
                        sram_w_lo_re = 1;
                        sram_w_lo_addr = {3'd0, output_rd_ptr[7:1]};
                        sram_w_hi_re = 1;
                        sram_w_hi_addr = {3'd0, output_rd_ptr[7:1]};
                    end
                end

                OUT_RD_WAIT: begin
                busy = 0;
                if (output_rd_ptr[0] == 1'b0) begin
                    sram_i_lo_re = 1;
                    sram_i_lo_addr = {3'd0, output_rd_ptr[7:1]};
                    sram_i_hi_re = 1;
                    sram_i_hi_addr = {3'd0, output_rd_ptr[7:1]};
                    if (sram_i_lo_state == 2'd2) begin
                        next_prefetch_reg = {sram_i_hi_rdata, sram_i_lo_rdata};
                        next_output_rd_ptr = output_rd_ptr + 8'd1;
                        if (output_rd_ptr == saved_input_ptr - 8'd1) begin
                            next_outputs_unread = 1'b0;
                        end
                    end
                end else begin
                    sram_w_lo_re = 1;
                    sram_w_lo_addr = {3'd0, output_rd_ptr[7:1]};
                    sram_w_hi_re = 1;
                    sram_w_hi_addr = {3'd0, output_rd_ptr[7:1]};
                    if (sram_w_lo_state == 2'd2) begin
                        next_prefetch_reg = {sram_w_hi_rdata, sram_w_lo_rdata};
                        next_output_rd_ptr = output_rd_ptr + 8'd1;
                        if (output_rd_ptr == saved_input_ptr - 8'd1) begin
                        next_outputs_unread = 1'b0;
                        end
                    end
                end
            end

            DONE: begin
                next_input_ptr = 0;
                next_output_rd_ptr = 0;
                next_row_counter = 0;
                next_out_idx = 0;
                next_sram_rd_ptr = 0;
                inference_done = 1;
            end

            default: next_row_counter = 8'd0;

    endcase

    // Errors
    if (start_inference_rise && (outputs_unread || next_outputs_unread)) begin
        overrun_err = 1'b1;
    end
    if ((weight_written || input_written) && busy) begin
        busy_blocked_err = 1'b1;
    end

    end

endmodule
                    








