`timescale 1ns / 10ps
 
module controller (
    input logic clk,
    input logic n_rst,
 
	// From AHB subordinate
    input logic [63:0] weight_val,
    input logic [63:0] input_val,
    input logic [63:0] bias_val,
    input logic [1:0] activation_mode,
    input logic weight_written, // talk about this with hillary
    input logic input_written, // talk about this with hillary
    input logic load_weights,
    input logic start_inference,
    input logic output_read, // pulse when AHB reads from 0x18
 
	// from systolic array
    input logic [63:0] corrected_activations,
    //input logic [1:0] infnan, // bit 1 = any inf, bit 0 = any nan
 
    // to ahb subordinate
    output logic busy,
    output logic weights_done,
    output logic inference_done,
    output logic [63:0] accel_output,
    output logic buf_occ_err,
    output logic overrun_err,
    output logic outputs_unread;
    //output logic nan_err,
   // output logic inf_err,

	// to systolic array
    output logic [63:0] sys_inputs, // both weight and input data
    output logic load_weights_sys, // 1 trate as weights, 0 treat as inputs
    output logic [63:0] sys_bias,
    output logic [2:0] sys_act_mode
);

	// FSM
	typedef enum logic [4:0] {
        IDLE,
        WR_W, // write weight to SRAM
        WR_W_WAIT, // hold
        WR_I, // write input to SRAM (assert we)
        WR_I_WAIT, // hold
        PRE_W, // read weight from SRAM (assert re)
        PRE_W_WAIT, // hold
        PRE_W_STORE, // latch SRAM data into buffer
        SHIFT_W, // feed weights from buffer to systolic
        W_DONE, // pulse weights_done, go to IDLE
        PRE_I, // read input from SRAM
        PRE_I_WAIT, // hold
        PRE_I_STORE, // latch SRAM data into buffer
        FEED_I, // feed inputs from buffer to systolic
        PRE_DRAIN, // wait for skew buffer delay
        CAPTURE, // latch one output per cycle into output buffer
        DONE  // pulse inference_done, go to IDLE
    } state_t;
 
    state_t curr_state, next_state;

	// Internals

	// Edge detection for load_weights and start_inference
    logic load_weights_prev;
    logic start_inference_prev;
    logic load_weights_rise;
    logic start_inference_rise;
 
    // weight_ptr and input_ptr count how many weight/inputs rows have been written to SRAM.
    logic [3:0] weight_ptr, next_weight_ptr;
    logic [3:0] input_ptr, next_input_ptr;
 
	// row_counter tracks which row we're currently reading from SRAM or
    // feeding to the systolic array.
    logic [3:0] row_counter, next_row_counter;
    logic [4:0] drain_counter, next_drain_counter;  // drain_counter counts down the pipeline delay after feeding inputs.
    logic [3:0] out_idx, next_out_idx;    // out_idx tracks which output we're capturing during CAPTURE state.
 
	// Buffers
    logic [63:0] data_buffer[0:7]; // weights or inputs
    logic [63:0] next_data_buffer[0:7];
    logic [63:0] output_buffer[0:7];
    logic [63:0] next_output_buffer[0:7];
 
    // Output read pointer
    // Increments each time AHB reads from address 0x18.
    logic [3:0] output_rd_ptr, next_output_rd_ptr;
 
    // Error and status tracking
    //logic outputs_unread, next_outputs_unread;
    logic next_outputs_unread;
	logic [3:0] saved_input_ptr, next_saved_input_ptr;
 
    // SRAM_W signals (sram for weights)
    logic [9:0] sram_w_lo_addr, sram_w_hi_addr;
    logic sram_w_lo_we, sram_w_hi_we;
    logic sram_w_lo_re, sram_w_hi_re;
    logic [31:0] sram_w_lo_wdata, sram_w_hi_wdata;
    logic [31:0] sram_w_lo_rdata, sram_w_hi_rdata;
    logic [1:0] sram_w_lo_state, sram_w_hi_state;
 
    // SRAM_I signals (sram for inputs)
    logic [9:0] sram_i_lo_addr, sram_i_hi_addr;
    logic sram_i_lo_we, sram_i_hi_we;
    logic sram_i_lo_re, sram_i_hi_re;
    logic [31:0] sram_i_lo_wdata, sram_i_hi_wdata;
    logic [31:0] sram_i_lo_rdata, sram_i_hi_rdata;
    logic [1:0] sram_i_lo_state, sram_i_hi_state;

    // Bias and activation mode go straight from AHB sub to systolic array.
    assign sys_bias = bias_val;
    assign sys_act_mode = {1'b0, activation_mode};
 
    // Edge detection: compare current level with previous-cycle value
    assign load_weights_rise = load_weights & ~load_weights_prev;
    assign start_inference_rise = start_inference & ~start_inference_prev;
 
    // Output to AHB: serve from output buffer at current read pointer
    assign accel_output = output_buffer[output_rd_ptr];
 
    // SRAM INSTANTIATIONS
    // 4 SRAMs total: 2 for weights (LO/HI halves), 2 for inputs (LO/HI halves).
    // This lets us read/write a full 64-bit value in one SRAM access cycle
    // by accessing both halves in parallel.
    // SRAM timing: asserting re or we puts it in BUSY state for 1 cycle,
    // then it goes to ACCESS state where data is available.
    // During BUSY, address and enable signals MUST stay constant.
    sram1024x32_wrapper SRAM_W_LO (
        .clk(clk),
        .n_rst(n_rst),
        .address(sram_w_lo_addr),
        .read_enable(sram_w_lo_re),
        .write_enable(sram_w_lo_we),
        .write_data(sram_w_lo_wdata),
        .read_data(sram_w_lo_rdata),
        .sram_state(sram_w_lo_state)
    );
 
    sram1024x32_wrapper SRAM_W_HI (
        .clk(clk),
        .n_rst(n_rst),
        .address(sram_w_hi_addr),
        .read_enable(sram_w_hi_re),
        .write_enable(sram_w_hi_we),
        .write_data(sram_w_hi_wdata),
        .read_data(sram_w_hi_rdata),
        .sram_state(sram_w_hi_state)
    );
 
    sram1024x32_wrapper SRAM_I_LO (
        .clk(clk),
        .n_rst(n_rst),
        .address(sram_i_lo_addr),
        .read_enable(sram_i_lo_re),
        .write_enable(sram_i_lo_we),
        .write_data(sram_i_lo_wdata),
        .read_data(sram_i_lo_rdata),
        .sram_state(sram_i_lo_state)
    );
 
    sram1024x32_wrapper SRAM_I_HI (
        .clk(clk),
        .n_rst(n_rst),
        .address(sram_i_hi_addr),
        .read_enable(sram_i_hi_re),
        .write_enable(sram_i_hi_we),
        .write_data(sram_i_hi_wdata),
        .read_data(sram_i_hi_rdata),
        .sram_state(sram_i_hi_state)
    );
 
    always_ff @(posedge clk, negedge n_rst) begin
        if (!n_rst) begin
            curr_state <= IDLE;
            load_weights_prev <= 1'b0;
            start_inference_prev <= 1'b0;
            weight_ptr <= 4'd0;
            input_ptr <= 4'd0;
            row_counter <= 4'd0;
            drain_counter <= 5'd0;
            out_idx <= 4'd0;
            output_rd_ptr <= 4'd0;
            outputs_unread <= 1'b0;
			saved_input_ptr <= 4'd0;
            for (int i = 0; i < 8; i++) begin
                data_buffer[i] <= 64'd0;
                output_buffer[i] <= 64'd0;
            end
        end else begin
            curr_state <= next_state;
            load_weights_prev <= load_weights;
            start_inference_prev <= start_inference;
            weight_ptr <= next_weight_ptr;
            input_ptr <= next_input_ptr;
            row_counter <= next_row_counter;
            drain_counter <= next_drain_counter;
            out_idx <= next_out_idx;
            output_rd_ptr <= next_output_rd_ptr;
            outputs_unread <= next_outputs_unread;
			saved_input_ptr <= next_saved_input_ptr;
            for (int i = 0; i < 8; i++) begin
                data_buffer[i] <= next_data_buffer[i];
                output_buffer[i] <= next_output_buffer[i];
            end
        end
    end
	
	// FSM
    always_comb begin
        next_state = curr_state;
 
        case (curr_state)
            IDLE: begin
                // SRAM writes first, then commands.
                // weight_written and input_written are one-cycle pulses.
                // load_weights_rise and start_inference_rise are edge-detected.
                if (weight_written)
                    next_state = WR_W;
                else if (input_written)
                    next_state = WR_I;
                else if (load_weights_rise)
                    next_state = PRE_W;
                else if (start_inference_rise)
                    next_state = FEED_I;
            end
 
            // Weight write to SRAM (2 states)
            WR_W: next_state = WR_W_WAIT;
            WR_W_WAIT: begin
                // Stay here until SRAM is done (state != BUSY)
                // SRAM states: 0=FREE, 1=BUSY, 2=ACCESS, 3=ERROR
                if (sram_w_lo_state != 2'd1)
                    next_state = IDLE;
            end
 
            // Input write to SRAM (2 states)
            WR_I: next_state = WR_I_WAIT;
            WR_I_WAIT: begin
                if (sram_i_lo_state != 2'd1)
                    next_state = IDLE;
            end
 
            // Weight pre-read from SRAM into buffer (3 states, loop 8x)
            PRE_W: next_state = PRE_W_WAIT;
            PRE_W_WAIT: begin
                if (sram_w_lo_state != 2'd1)
                    next_state = PRE_W_STORE;
            end
            PRE_W_STORE: begin
                if (row_counter == weight_ptr - 1) // read all weight rows
                    next_state = SHIFT_W;
                else
                    next_state = PRE_W;
            end
 
            // Feed weights from buffer to systolic (stay for 8 cycles)
            SHIFT_W: begin
                if (row_counter == weight_ptr - 1) // fed all rows
                    next_state = W_DONE;
            end
 
            W_DONE: next_state = IDLE;
 
            // Input pre-read from SRAM into buffer (3 states, loop Nx)
            PRE_I: next_state = PRE_I_WAIT;
            PRE_I_WAIT: begin
                if (sram_i_lo_state != 2'd1)
                    next_state = PRE_I_STORE;
            end
            PRE_I_STORE: begin
                // input_ptr tells us how many vectors were written
                if (row_counter == input_ptr - 1)
                    next_state = FEED_I;
                else
                    next_state = PRE_I;
            end
 
            // Feed inputs from buffer to systolic (stay for N cycles)
            FEED_I: begin
                if (row_counter == input_ptr - 1)
                    next_state = PRE_DRAIN;
            end
 
            // Wait for pipeline to drain
            PRE_DRAIN: begin
                if (drain_counter == 5'd0)
                    next_state = CAPTURE;
            end
 
            // Capture outputs one per cycle
            CAPTURE: begin
                if (out_idx == saved_input_ptr - 1)
                    next_state = DONE;
            end
 
            DONE: next_state = IDLE;
 
            default: next_state = IDLE;
        endcase
    end
 
	// FSM outputs
    always_comb begin
        // Status signals
        busy = 1'b0;
        weights_done = 1'b0;
        inference_done = 1'b0;
 
        // Systolic signals
        sys_inputs = 64'd0;
        load_weights_sys = 1'b0;
 
        // Error signals
        buf_occ_err = 1'b0;
        overrun_err = 1'b0;
        //nan_err = infnan[0]; // from systolic
        //inf_err = infnan[1]; // from systolic
 
        sram_w_lo_addr = 10'd0;
        sram_w_lo_we = 1'b0;
        sram_w_lo_re = 1'b0;
        sram_w_lo_wdata = 32'd0;
        sram_w_hi_addr = 10'd0;
        sram_w_hi_we = 1'b0;
        sram_w_hi_re = 1'b0;
        sram_w_hi_wdata = 32'd0;
 
        sram_i_lo_addr = 10'd0;
        sram_i_lo_we = 1'b0;
        sram_i_lo_re = 1'b0;
        sram_i_lo_wdata = 32'd0;
        sram_i_hi_addr = 10'd0;
        sram_i_hi_we = 1'b0;
        sram_i_hi_re = 1'b0;
        sram_i_hi_wdata = 32'd0;
 
        // Counter defaults: hold current value
        next_weight_ptr = weight_ptr;
        next_input_ptr = input_ptr;
        next_row_counter = row_counter;
        next_drain_counter = drain_counter;
        next_out_idx = out_idx;
        next_output_rd_ptr = output_rd_ptr;
        next_outputs_unread = outputs_unread;
		next_saved_input_ptr = saved_input_ptr;
 
        // Buffer defaults: hold current value
        for (int i = 0; i < 8; i++) begin
            next_data_buffer[i] = data_buffer[i];
            next_output_buffer[i] = output_buffer[i];
        end
 
        // Output read pointer: advance when AHB reads output register
        if (output_read) begin
            next_output_rd_ptr = output_rd_ptr + 1;
            // If we've read all outputs, clear the unread flag
            if (output_rd_ptr == saved_input_ptr - 1)
                next_outputs_unread = 1'b0;
        end
 
        // Errors
        if (weight_ptr > 4'd8)
            buf_occ_err = 1'b1;
        if (input_ptr > 4'd8)
            buf_occ_err = 1'b1;
        if (start_inference_rise && outputs_unread)
            overrun_err = 1'b1;
 
		// FSM logic
        case (curr_state)
 
            IDLE: begin
                busy = 1'b0;
                next_row_counter = 4'd0;
                next_out_idx = 4'd0;
                if (input_written) begin
                    next_data_buffer[input_ptr] = input_val;
                end
            end
 
            // WR_W: Write weight_val to SRAM_W_LO and SRAM_W_HI in parallel.
            // Address = weight_ptr (each ptr value = one 64-bit row).
            // LO has bits [31:0], HI has bits [63:32].
            WR_W: begin
                sram_w_lo_we = 1'b1;
                sram_w_lo_addr = {6'd0, weight_ptr};
                sram_w_lo_wdata = weight_val[31:0];
                sram_w_hi_we = 1'b1;
                sram_w_hi_addr = {6'd0, weight_ptr};
                sram_w_hi_wdata = weight_val[63:32];
            end
 
            // WR_W_WAIT: Hold SRAM write signals stable until SRAM finishes.
            WR_W_WAIT: begin
                sram_w_lo_we = 1'b1;
                sram_w_lo_addr = {6'd0, weight_ptr};
                sram_w_lo_wdata = weight_val[31:0];
                sram_w_hi_we = 1'b1;
                sram_w_hi_addr = {6'd0, weight_ptr};
                sram_w_hi_wdata = weight_val[63:32];
                // Increment pointer AFTER write completes
                if (sram_w_lo_state != 2'd1)
                    next_weight_ptr = weight_ptr + 1;
            end

            WR_I: begin
                sram_i_lo_we = 1'b1;
                sram_i_lo_addr = {6'd0, input_ptr};
                sram_i_lo_wdata = input_val[31:0];
                sram_i_hi_we = 1'b1;
                sram_i_hi_addr = {6'd0, input_ptr};
                sram_i_hi_wdata = input_val[63:32];
            end

            WR_I_WAIT: begin
            sram_i_lo_we = 1'b1;
            sram_i_lo_addr = {6'd0, input_ptr};
            sram_i_lo_wdata = input_val[31:0];
            sram_i_hi_we = 1'b1;
            sram_i_hi_addr = {6'd0, input_ptr};
            sram_i_hi_wdata = input_val[63:32];
            if (sram_i_lo_state != 2'd1) begin
                next_input_ptr = input_ptr + 1;
                next_data_buffer[input_ptr] = input_val; // double cache
            end
            end
 
            // PRE_W: Start reading weight row from SRAM.
            // Both LO and HI SRAMs read the same address (row_counter)
            PRE_W: begin
                busy = 1'b1;
                sram_w_lo_re = 1'b1;
                sram_w_lo_addr = {6'd0, row_counter};
                sram_w_hi_re = 1'b1;
                sram_w_hi_addr = {6'd0, row_counter};
            end

            PRE_W_WAIT: begin
                busy = 1'b1;
                sram_w_lo_re = 1'b1;
                sram_w_lo_addr = {6'd0, row_counter};
                sram_w_hi_re = 1'b1;
                sram_w_hi_addr = {6'd0, row_counter};
            end
 
            // PRE_W_STORE: SRAM data is ready. Latch it into the buffer.
            // Combine LO and HI into one 64-bit value.
            // Then increment row_counter for the next read.
            PRE_W_STORE: begin
                busy = 1'b1;
                next_data_buffer[row_counter] = {sram_w_hi_rdata, sram_w_lo_rdata};
                // If this was the last row, reset counter for SHIFT_W phase
                // Otherwise increment for next SRAM read
                if (row_counter == weight_ptr - 1)
                    next_row_counter = 4'd0;
                else
                    next_row_counter = row_counter + 1;
            end
 
            // SHIFT_W: Feed weight data from buffer to systolic array.
            // load_weights_sys = 1 tells systolic to shift weights into PEs.
            // row_counter was reset when entering this state from PRE_W_STORE.
            SHIFT_W: begin
                busy = 1'b1;
                load_weights_sys = 1'b1;
                // Transpose + reverse: feed rightmost column first
                sys_inputs = {data_buffer[7][(7-row_counter)*8 +: 8],
                              data_buffer[6][(7-row_counter)*8 +: 8],
                              data_buffer[5][(7-row_counter)*8 +: 8],
                              data_buffer[4][(7-row_counter)*8 +: 8],
                              data_buffer[3][(7-row_counter)*8 +: 8],
                              data_buffer[2][(7-row_counter)*8 +: 8],
                              data_buffer[1][(7-row_counter)*8 +: 8],
                              data_buffer[0][(7-row_counter)*8 +: 8]};
                next_row_counter = row_counter + 1;
            end
 
            // W_DONE: All weights loaded. Pulse weights_done so AHB sub
            // clears the control register bit. Reset weight_ptr for next time.
            W_DONE: begin
                weights_done = 1'b1;
                next_weight_ptr = 4'd0;
                next_row_counter = 4'd0;
            end
 
            // PRE_I: Start reading input vector from SRAM.
            PRE_I: begin
                busy = 1'b1;
                sram_i_lo_re = 1'b1;
                sram_i_lo_addr = {6'd0, row_counter};
                sram_i_hi_re = 1'b1;
                sram_i_hi_addr = {6'd0, row_counter};
            end
 
            // PRE_I_WAIT: Hold read signals while SRAM is busy.
            PRE_I_WAIT: begin
                busy = 1'b1;
                sram_i_lo_re = 1'b1;
                sram_i_lo_addr = {6'd0, row_counter};
                sram_i_hi_re = 1'b1;
                sram_i_hi_addr = {6'd0, row_counter};
            end
 
            // PRE_I_STORE: SRAM data is ready. Latch into buffer.
            PRE_I_STORE: begin
                busy = 1'b1;
                next_data_buffer[row_counter] = {sram_i_hi_rdata, sram_i_lo_rdata};
                if (row_counter == input_ptr - 1)
                    next_row_counter = 4'd0;
                else
                    next_row_counter = row_counter + 1;
            end
 
            // FEED_I: Feed input data from buffer to systolic array.
            // row_counter tracks which vector we're feeding.
            FEED_I: begin
                busy = 1'b1;
                load_weights_sys = 1'b0;
                sys_inputs = data_buffer[row_counter];
                next_row_counter = row_counter + 1;
                // When we feed the last vector, load drain counter
                if (row_counter == input_ptr - 1) begin
                    next_drain_counter = 5'd14 - {1'b0, input_ptr[3:0]};
                    next_saved_input_ptr = input_ptr; // SAVE HERE instead of DONE
                end
            end
 
            // PRE_DRAIN: Wait for the systolic pipeline to process.
            // Decrement drain_counter each cycle. When it hits 0,
            // the first output is valid.
            PRE_DRAIN: begin
                busy = 1'b1;
                if (drain_counter != 5'd0) // prevention against underflow
                    next_drain_counter = drain_counter - 1;
                // else
                //     next_drain_counter = CAPTURE_WINDOW; //ADDITION
                next_row_counter = 4'd0; // reset for CAPTURE indexing
            end
 
            // CAPTURE: Latch one output per cycle from the systolic array
            // into the output buffer. The systolic array produces outputs
            // one per cycle during the drain phase.
            CAPTURE: begin
                busy = 1'b1;
                // if (corrected_activations != 64'd0) begin
                //     next_output_buffer[out_idx] = corrected_activations;
                //     next_out_idx = out_idx + 1;
                // end
                // if (drain_counter != 5'd0)
                //     next_drain_counter = drain_counter - 1;
                next_output_buffer[out_idx] = corrected_activations;
                next_out_idx = out_idx + 1;
            end
 
            // DONE: Inference complete. Signal AHB sub.
            // Set outputs_unread flag (for overrun detection).
            // Reset pointers for next operation.
            DONE: begin
                inference_done = 1'b1;
                next_outputs_unread = 1'b1;
				// next_saved_input_ptr = input_ptr; // save before clearing
                next_input_ptr = 4'd0;
                next_output_rd_ptr = 4'd0;
                next_row_counter = 4'd0;
                next_out_idx = 4'd0;
            end
 
            default: begin
                next_row_counter = 4'd0;
            end
        endcase
    end
 
endmodule
