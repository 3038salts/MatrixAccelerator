`timescale 1ns / 10ps
/* verilator coverage_off */

module tb_controller ();

    localparam CLK_PERIOD = 10ns;

    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars;
    end

    logic clk, n_rst;
    logic [63:0] weight_val, input_val, bias_val;
    logic [1:0] activation_mode;
    logic weight_written, input_written;
    logic load_weights, start_inference;
    logic output_read;
    logic [63:0] corrected_activations;
    logic busy, weights_done, inference_done;
    logic [63:0] accel_output;
    logic buf_occ_err, overrun_err, outputs_unread, busy_blocked_err;
    logic [63:0] sys_inputs;
    logic load_weights_sys;
    logic [63:0] sys_bias;
    logic [2:0] sys_act_mode;
    int cycle_count;

    // clockgen
    always begin
        clk = 0;
        #(CLK_PERIOD / 2.0);
        clk = 1;
        #(CLK_PERIOD / 2.0);
    end

    task reset_dut();
        n_rst = 0;
        weight_val = 0; input_val = 0; bias_val = 0;
        activation_mode = 0; weight_written = 0; input_written = 0;
        load_weights = 0; start_inference = 0; output_read = 0;
        @(negedge clk);
        n_rst = 1;
        @(posedge clk);
    endtask

    controller DUT (
        .clk(clk), .n_rst(n_rst),
        .weight_val(weight_val), .input_val(input_val), .bias_val(bias_val),
        .activation_mode(activation_mode),
        .weight_written(weight_written), .input_written(input_written),
        .load_weights(load_weights), .start_inference(start_inference),
        .output_read(output_read),
        .corrected_activations(corrected_activations),
        .busy(busy), .weights_done(weights_done), .inference_done(inference_done),
        .accel_output(accel_output),
        .buf_occ_err(buf_occ_err), .overrun_err(overrun_err),
        .outputs_unread(outputs_unread), .busy_blocked_err(busy_blocked_err),
        .sys_inputs(sys_inputs), .load_weights_sys(load_weights_sys),
        .sys_bias(sys_bias), .sys_act_mode(sys_act_mode)
    );

    // Systollic array simulation
    always_comb begin
        if (DUT.curr_state == DUT.CAPTURE || DUT.curr_state == DUT.STREAM_CAP) begin
            corrected_activations = {32'hBEEF0000, 24'd0, DUT.out_idx}; 
        end else begin
            corrected_activations = 64'd0;
        end
    end

    task write_weight(input logic [63:0] data);
        @(negedge clk);
        weight_val = data;
        weight_written = 1;
        @(posedge clk);
        @(negedge clk);
        weight_written = 0;
        wait(DUT.curr_state == DUT.IDLE);
        @(negedge clk);
    endtask

    task write_input(input logic [63:0] data);
        @(negedge clk);
        input_val = data;
        input_written = 1;
        @(posedge clk);
        @(negedge clk);
        input_written = 0;
        wait(DUT.curr_state == DUT.IDLE);
        @(negedge clk);
    endtask

    task trigger_load_weights();
        @(negedge clk);
        load_weights = 1;
        wait(weights_done == 1);
        @(negedge clk);
        load_weights = 0;
        @(negedge clk);
    endtask

    task trigger_inference();
        @(negedge clk);
        start_inference = 1;
        wait(inference_done == 1);
        @(negedge clk);
        start_inference = 0;
        @(negedge clk);
    endtask

    initial begin
        n_rst = 1;
        reset_dut;

        // Test 1: Reset
        $display("Test 1: Reset Check");
        reset_dut();
        if (busy !== 0 || DUT.curr_state !== DUT.IDLE) $error("Test 1 Failed");

        // Test 2: Weight Write
        $display("Test 2: Weight Write");
        write_weight(64'hAAAA);
        if (DUT.weight_ptr !== 1) $error("Test 2 Failed");

        // Test 3: Input Write
        $display("Test 3: Input Write");
        reset_dut();
        write_input(64'hBBBB);
        if (DUT.input_ptr !== 1) $error("Test 3 Failed");

        // Test 4: Load Weights
        $display("Test 4: Load Weights FSM");
        reset_dut();
        for (int i = 0; i < 4; i++) write_weight(64'h1111);
        trigger_load_weights();
        if (DUT.weight_ptr !== 0 || DUT.curr_state !== DUT.IDLE) $error("Test 4 Failed");

        // Test 5: Buffer Load
        $display("Test 5: Check Sys Inputs during SHIFT_W");
        reset_dut();
        for (int i = 0; i < 4; i++) write_weight(64'hFFFF_FFFF_FFFF_FFFF);
        @(posedge clk);
        load_weights = 1;
        wait(DUT.curr_state == DUT.SHIFT_W);
        #1; // Wait for comb logic
        if (load_weights_sys !== 1 || sys_inputs === 0) $error("Test 5 Failed");
        wait(weights_done);
        load_weights = 0;

        // Test 6: Inference FSM
        $display("Test 6: Inference FSM Flow");
        reset_dut();
        for (int i = 0; i < 4; i++) write_weight(64'h1111);
        trigger_load_weights();
        for (int i = 0; i < 4; i++) write_input(64'h2222);
        trigger_inference(); // If it hangs here, the FSM is broken
        $display("Test 6 Passed");

        // Test 7: SysInputs Timing
        $display("Test 7: SysInputs during FEED_I");
        reset_dut();
        for (int i = 0; i < 4; i++) write_weight(64'h1111);
        trigger_load_weights();
        for (int i = 0; i < 4; i++) write_input(64'h2222);
        @(posedge clk);
        start_inference = 1;
        wait(DUT.curr_state == DUT.FEED_I);
        #1;
        if (sys_inputs === 0 || load_weights_sys !== 0) $error("Test 7 Failed");
        wait(inference_done);
        start_inference = 0;

        // Test 8: Drain Counter
        $display("Test 8: Drain Counter Check");
        reset_dut();
        for (int i = 0; i < 4; i++) write_weight(64'h1111);
        trigger_load_weights();
        for (int i = 0; i < 4; i++) write_input(64'h2222);
        @(posedge clk);
        start_inference = 1;
        wait(DUT.curr_state == DUT.PRE_DRAIN);
        if (DUT.drain_counter === 0) $error("Test 8 Failed");
        wait(inference_done);
        start_inference = 0;

        // Test 9: Output Cap
        $display("Test 9: Output Capture Check");
        reset_dut();
        for (int i = 0; i < 4; i++) write_weight(64'h1111);
        trigger_load_weights();
        for (int i = 0; i < 4; i++) write_input(64'h2222);
        trigger_inference();
        if (outputs_unread !== 1 || DUT.output_buffer[0] !== 64'hBEEF000000000000) $error("Test 9 Failed");

        // Test 10: Output Read Ptr
        $display("Test 10: Output Read Advancing");
        for (int i = 0; i < 4; i++) begin
            @(posedge clk);
            output_read = 1;
            @(posedge clk);
            output_read = 0;
        end
        #1;
        if (outputs_unread !== 0 || DUT.output_rd_ptr !== 4) $error("Test 10 Failed");

        // Test 11: Buf Occ Err
        $display("Test 11: Buffer Occupancy Error");
        reset_dut();
        for (int i = 0; i < 9; i++) write_weight(64'h1111);
        if (buf_occ_err !== 1) $error("Test 11 Failed");

        // Test 12: Overrun Err
        $display("Test 12: Overrun Error");
        reset_dut();
        for (int i = 0; i < 4; i++) write_weight(64'h1111);
        trigger_load_weights();
        for (int i = 0; i < 4; i++) write_input(64'h2222);
        trigger_inference();
        // Start again without reading outputs
        @(posedge clk);
        start_inference = 1;
        #1;
        if (overrun_err !== 1) $error("Test 12 Failed");
        start_inference = 0;

        // Test 13: Edge Detect
        $display("Test 13: Edge Detection");
        reset_dut();
        for (int i = 0; i < 4; i++) write_weight(64'h1111);
        @(posedge clk);
        load_weights = 1;
        repeat(5) @(posedge clk); // Hold it high
        wait(weights_done);
        load_weights = 0;
        @(posedge clk);
        @(posedge clk);
        #1;
        if (DUT.curr_state !== DUT.IDLE) $error("Test 13 Failed");

        // Test 14: Passthrough
        $display("Test 14: Direct Passthroughs");
        reset_dut();
        bias_val = 64'hCAFE;
        activation_mode = 2'd3;
        @(posedge clk);
        if (sys_bias !== 64'hCAFE || sys_act_mode !== 3'd3) $error("Test 14 Failed");

        // Test 15: 55 Cycle Timing
        $display("Test 15: Cycle Timing Check");
        reset_dut();
        for (int i = 0; i < 8; i++) write_weight(64'h1111);
        trigger_load_weights();
        for (int i = 0; i < 8; i++) write_input(64'h2222);
        @(posedge clk);
        start_inference = 1;
        cycle_count = 0;
        while (!inference_done) begin
            @(posedge clk);
            cycle_count++;
        end
        start_inference = 0;
        if (cycle_count > 55) $error("Test 15 Failed (Took %0d cycles)", cycle_count);

        // Test 16: Back to Back Inference
        $display("Test 16: Back to Back Inference");
        // Clear outputs from test 15
        for (int i = 0; i < 8; i++) begin
            @(posedge clk);
            output_read = 1;
            @(posedge clk);
            output_read = 0;
        end
        for (int i = 0; i < 4; i++) write_input(64'h3333);
        trigger_inference();
        if (outputs_unread !== 1 || DUT.curr_state !== DUT.IDLE) $error("Test 16 Failed");

        // Test 17: Partial Fill
        $display("Test 17: Partial Fill");
        reset_dut();
        for (int i = 0; i < 3; i++) write_weight(64'h1111);
        trigger_load_weights();
        for (int i = 0; i < 3; i++) write_input(64'h2222);
        trigger_inference();
        if (DUT.curr_state !== DUT.IDLE) $error("Test 17 Failed");

        // Test 18: Streaming Bonus
        $display("Test 18: Streaming Logic");
        reset_dut();
        for (int i = 0; i < 8; i++) write_weight(64'h1111);
        trigger_load_weights();
        for (int i = 0; i < 16; i++) write_input(64'h2222);
        @(posedge clk);
        start_inference = 1;
        cycle_count = 0;
        while (!inference_done) begin
            @(posedge clk);
            cycle_count++;
        end
        start_inference = 0;
        // If it stalls, it will take ~60+ cycles. If streaming perfectly, (2 prime SRAm + 16 to feed + 28 to drain)
        if (cycle_count > 48) $error("Test 18 Failed (Streaming took %0d cycles)", cycle_count);

        // Test 19: Busy Blocked Err
        $display("Test 19: Busy Blocked Error");
        reset_dut();
        write_weight(64'h1111);
        @(posedge clk);
        load_weights = 1;
        @(posedge clk); // FSM leaves IDLE, busy goes high
        input_val = 64'h2222;
        input_written = 1;
        #1; // Wait for comb logic
        if (busy_blocked_err !== 1) $error("Test 19 Failed");
        @(posedge clk);
        input_written = 0;
        wait(weights_done);
        load_weights = 0;

        $finish;
    end
endmodule

/* verilator coverage_on */
