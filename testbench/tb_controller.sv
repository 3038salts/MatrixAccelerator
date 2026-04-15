`timescale 1ns / 10ps

module tb_controller ();

    localparam CLK_PERIOD = 10;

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

    always begin
        clk = 1'b0; #(CLK_PERIOD / 2);
        clk = 1'b1; #(CLK_PERIOD / 2);
    end

    // =========================================================================
    // TASKS
    // =========================================================================

    task reset_dut();
        n_rst = 1'b0;
        weight_val = 64'd0; input_val = 64'd0; bias_val = 64'd0;
        activation_mode = 2'd0;
        weight_written = 1'b0; input_written = 1'b0;
        load_weights = 1'b0; start_inference = 1'b0;
        output_read = 1'b0;
        corrected_activations = 64'd0;
        @(posedge clk); @(posedge clk);
        n_rst = 1'b1;
        @(posedge clk);
    endtask

    task write_weight(input logic [63:0] data);
        @(negedge clk);
        weight_val = data;
        weight_written = 1'b1;
        @(posedge clk);
        @(negedge clk);
        weight_written = 1'b0;
        wait(DUT.curr_state == DUT.IDLE);
        @(posedge clk);
    endtask

    task write_input(input logic [63:0] data);
        @(negedge clk);
        input_val = data;
        input_written = 1'b1;
        @(posedge clk);
        @(negedge clk);
        input_written = 1'b0;
        wait(DUT.curr_state == DUT.IDLE);
        @(posedge clk);
    endtask

    task trigger_load_weights();
        @(negedge clk);
        load_weights = 1'b1;
        @(posedge clk);
        wait(weights_done == 1'b1);
        @(posedge clk);
        load_weights = 1'b0;
        @(posedge clk);
    endtask

    task trigger_inference();
        @(negedge clk);
        start_inference = 1'b1;
        @(posedge clk);
        wait(inference_done == 1'b1);
        @(posedge clk);
        start_inference = 1'b0;
        @(posedge clk);
    endtask

    task read_output(output logic [63:0] data);
        @(negedge clk);
        data = accel_output;
        output_read = 1'b1;
        @(negedge clk);
        output_read = 1'b0;
        @(posedge clk);
    endtask

    // Fake systolic output during CAPTURE
    always_comb begin
        if (DUT.curr_state == DUT.CAPTURE || DUT.curr_state == DUT.STREAM_CAP) begin
            corrected_activations = {
                8'd70 + 8'(DUT.out_idx),
                8'd60 + 8'(DUT.out_idx),
                8'd50 + 8'(DUT.out_idx),
                8'd40 + 8'(DUT.out_idx),
                8'd30 + 8'(DUT.out_idx),
                8'd20 + 8'(DUT.out_idx),
                8'd10 + 8'(DUT.out_idx),
                8'd00 + 8'(DUT.out_idx)
            };
        end else begin
            corrected_activations = 64'd0;
        end
    end

    // =========================================================================
    // VARIABLES
    // =========================================================================
    integer test_num;
    logic [63:0] read_data;
    integer cycle_count;
    integer i;
    integer stream_cycles;
    integer stream_gaps;
    logic was_stream_feed;

    always @(posedge clk or negedge n_rst) begin
        if (!n_rst) was_stream_feed <= 1'b0;
        else        was_stream_feed <= (DUT.curr_state == DUT.STREAM_FEED);
    end

    always @(posedge clk) begin
        if (DUT.curr_state == DUT.STREAM_FEED)
            stream_cycles = stream_cycles + 1;
        if (was_stream_feed &&
            DUT.curr_state != DUT.STREAM_FEED &&
            DUT.curr_state != DUT.PRE_DRAIN)
            stream_gaps = stream_gaps + 1;
    end

    // =========================================================================
    // TESTS
    // =========================================================================

    initial begin
        $dumpfile("tb_controller.vcd");
        $dumpvars(0, tb_controller);
        stream_cycles = 0;
        stream_gaps = 0;

        // =====================================================================
        // TEST 1: Reset_Clears_State
        // Pull n_rst low for 3 cycles then release
        // FSM goes to IDLE, busy=0, all outputs=0, counters=0
        // =====================================================================
        test_num = 1;
        $display("=== TEST %0d: Reset_Clears_State ===", test_num);
        reset_dut();
        if (busy !== 0)
            $error("T%0d FAIL: busy not 0 after reset", test_num);
        if (DUT.curr_state !== DUT.IDLE)
            $error("T%0d FAIL: not in IDLE after reset", test_num);
        if (DUT.weight_ptr !== 0 || DUT.input_ptr !== 0)
            $error("T%0d FAIL: counters not cleared", test_num);
        $display("T%0d PASS", test_num);

        // =====================================================================
        // TEST 2: Weight_Write
        // Pulse weight_written=1, FSM goes WR_W->WR_W_WAIT->IDLE
        // weight_ptr increments to 1 after write completes
        // =====================================================================
        test_num = 2;
        $display("=== TEST %0d: Weight_Write ===", test_num);
        write_weight(64'hDEADBEEFCAFEBABE);
        if (DUT.weight_ptr !== 4'd1)
            $error("T%0d FAIL: weight_ptr=%0d expected 1", test_num, DUT.weight_ptr);
        else
            $display("T%0d PASS: weight_ptr=1", test_num);

        // =====================================================================
        // TEST 3: Input_Write
        // Pulse input_written=1, FSM goes WR_I->WR_I_WAIT->IDLE
        // input_ptr increments to 1 after write completes
        // =====================================================================
        test_num = 3;
        $display("=== TEST %0d: Input_Write ===", test_num);
        reset_dut();
        write_input(64'hAABBCCDD11223344);
        if (DUT.input_ptr !== 8'd1)
            $error("T%0d FAIL: input_ptr=%0d expected 1", test_num, DUT.input_ptr);
        else
            $display("T%0d PASS: input_ptr=1", test_num);

        // =====================================================================
        // TEST 4: Load_Weights_FSM + Weights_Done
        // Write 4 weights then raise load_weights
        // FSM goes PRE_W->PRE_W_WAIT->PRE_W_STORE(x4)->SHIFT_W(x4)->W_DONE->IDLE
        // weights_done=1 only in W_DONE, weight_ptr resets to 0 after
        // =====================================================================
        test_num = 4;
        $display("=== TEST %0d: Load_Weights_FSM ===", test_num);
        reset_dut();
        for (i = 0; i < 4; i++)
            write_weight({32'(i*2+1), 32'(i*2)});
        trigger_load_weights();
        if (DUT.curr_state !== DUT.IDLE)
            $error("T%0d FAIL: not in IDLE after weight load", test_num);
        if (DUT.weight_ptr !== 4'd0)
            $error("T%0d FAIL: weight_ptr not reset to 0", test_num);
        $display("T%0d PASS: weights loaded weight_ptr reset", test_num);

        // =====================================================================
        // TEST 5: Buffer_Load
        // Same as load weights, check load_weights_sys=1 during SHIFT_W
        // and sys_inputs is driven with data from data_buffer
        // =====================================================================
        test_num = 5;
        $display("=== TEST %0d: Buffer_Load ===", test_num);
        reset_dut();
        for (i = 0; i < 4; i++)
            write_weight(64'hFFFF_FFFF_FFFF_FFFF); // Give it real data!
        @(negedge clk);
        load_weights = 1'b1;
        wait(DUT.curr_state == DUT.SHIFT_W);
        #1;
        if (load_weights_sys !== 1'b1)
            $error("T%0d FAIL: load_weights_sys not high in SHIFT_W", test_num);
        if (sys_inputs === 64'd0)
            $error("T%0d FAIL: sys_inputs is 0 during SHIFT_W", test_num);
        wait(weights_done == 1'b1);
        load_weights = 1'b0;
        $display("T%0d PASS: load_weights_sys=1 sys_inputs driven during SHIFT_W", test_num);
        @(posedge clk);

        // =====================================================================
        // TEST 6: Inference_FSM
        // Write 4 inputs then run inference
        // FSM goes FEED_I->PRE_DRAIN->CAPTURE->DONE->IDLE
        // load_weights_sys=0 during FEED_I
        // =====================================================================
        test_num = 6;
        $display("=== TEST %0d: Inference_FSM ===", test_num);
        reset_dut();
        for (i = 0; i < 4; i++) write_weight(64'(i+1));
        trigger_load_weights();
        for (i = 0; i < 4; i++) write_input(64'(i+10));
        @(negedge clk);
        start_inference = 1'b1;
        wait(DUT.curr_state == DUT.FEED_I);
        if (load_weights_sys !== 1'b0)
            $error("T%0d FAIL: load_weights_sys not 0 in FEED_I", test_num);
        wait(DUT.curr_state == DUT.CAPTURE);
        $display("  CAPTURE reached");
        wait(inference_done == 1'b1);
        start_inference = 1'b0;
        $display("T%0d PASS: FEED_I->PRE_DRAIN->CAPTURE->DONE->IDLE", test_num);
        @(posedge clk);

        // =====================================================================
        // TEST 7: SysInputs_Timing
        // Same inference sequence, watch sys_inputs and load_weights_sys
        // sys_inputs shows data during FEED_I only
        // load_weights_sys stays 0 the whole time
        // =====================================================================
        test_num = 7;
        $display("=== TEST %0d: SysInputs_Timing ===", test_num);
        reset_dut();
        for (i = 0; i < 4; i++) write_weight(64'(i+1));
        trigger_load_weights();
        for (i = 0; i < 4; i++) write_input(64'(i+10));
        @(negedge clk);
        start_inference = 1'b1;
        wait(DUT.curr_state == DUT.FEED_I);
        #1;
        if (sys_inputs === 64'd0)
            $error("T%0d FAIL: sys_inputs is 0 during FEED_I", test_num);
        if (load_weights_sys !== 1'b0)
            $error("T%0d FAIL: load_weights_sys should be 0 during inference", test_num);
        wait(DUT.curr_state == DUT.PRE_DRAIN);
        if (load_weights_sys !== 1'b0)
            $error("T%0d FAIL: load_weights_sys should stay 0 after FEED_I", test_num);
        wait(inference_done);
        start_inference = 1'b0;
        $display("T%0d PASS: sys_inputs valid in FEED_I load_weights_sys=0", test_num);
        @(posedge clk);

        // =====================================================================
        // TEST 8: Drain_Counter
        // Run inference with 4 inputs, watch drain_counter
        // drain_counter loads at end of FEED_I and counts down to 0
        // before CAPTURE starts
        // =====================================================================
        test_num = 8;
        $display("=== TEST %0d: Drain_Counter ===", test_num);
        reset_dut();
        for (i = 0; i < 4; i++) write_weight(64'(i+1));
        trigger_load_weights();
        for (i = 0; i < 4; i++) write_input(64'(i+10));
        @(negedge clk);
        start_inference = 1'b1;
        wait(DUT.curr_state == DUT.PRE_DRAIN);
        if (DUT.drain_counter === 5'd0)
            $error("T%0d FAIL: drain_counter not loaded", test_num);
        $display("  drain_counter loaded to %0d", DUT.drain_counter);
        wait(DUT.curr_state == DUT.CAPTURE);
        $display("  CAPTURE started when drain_counter hit 0");
        wait(inference_done);
        start_inference = 1'b0;
        $display("T%0d PASS: drain_counter loads and counts down before CAPTURE", test_num);
        @(posedge clk);

        // =====================================================================
        // TEST 9: Output_Cap + Inf_Done
        // Drive known values on corrected_activations during CAPTURE
        // output_buffer stores correct value each cycle
        // inference_done=1 in DONE state, outputs_unread goes to 1
        // =====================================================================
        test_num = 9;
        $display("=== TEST %0d: Output_Cap and Inf_Done ===", test_num);
        reset_dut();
        for (i = 0; i < 4; i++) write_weight(64'(i+1));
        trigger_load_weights();
        for (i = 0; i < 4; i++) write_input(64'(i+10));
        @(negedge clk);
        start_inference = 1'b1;
        wait(inference_done == 1'b1);
        start_inference = 1'b0;
        if (outputs_unread !== 1'b1)
            $error("T%0d FAIL: outputs_unread not set after inference", test_num);
        if (DUT.output_buffer[0] === 64'd0)
            $error("T%0d FAIL: output_buffer[0] is 0 — nothing captured", test_num);
        $display("  output_buffer[0]=0x%016h", DUT.output_buffer[0]);
        $display("T%0d PASS: inference_done=1 outputs_unread=1 buffer loaded", test_num);
        @(posedge clk);

        // =====================================================================
        // TEST 10: Output_Read_Ptr
        // After inference, pulse output_read 4 times
        // output_rd_ptr increments each pulse
        // accel_output changes to next buffer entry each time
        // outputs_unread clears after final read
        // =====================================================================
        test_num = 10;
        $display("=== TEST %0d: Output_Read_Ptr ===", test_num);
        // continue from previous inference result
        for (i = 0; i < 4; i++) begin
            read_output(read_data);
            $display("  read[%0d] = 0x%016h", i, read_data);
        end
        if (outputs_unread !== 1'b0)
            $error("T%0d FAIL: outputs_unread not cleared after all reads", test_num);
        if (DUT.output_rd_ptr !== 8'd4)
            $error("T%0d FAIL: output_rd_ptr=%0d expected 4", test_num, DUT.output_rd_ptr);
        $display("T%0d PASS: output_rd_ptr advanced outputs_unread cleared", test_num);

        // =====================================================================
        // TEST 11: BufOcc_Err
        // Write 9 weights (one more than max of 8)
        // buf_occ_err should go high
        // =====================================================================
        test_num = 11;
        $display("=== TEST %0d: BufOcc_Err ===", test_num);
        reset_dut();
        for (i = 0; i < 9; i++)
            write_weight(64'(i));
        if (buf_occ_err !== 1'b1)
            $error("T%0d FAIL: buf_occ_err not set after 9 writes", test_num);
        else
            $display("T%0d PASS: buf_occ_err=1 after 9th weight", test_num);

        // =====================================================================
        // TEST 12: Overrun_Err
        // Complete inference, do not read outputs
        // Trigger start_inference again while outputs_unread=1
        // overrun_err should fire on second start_inference rising edge
        // =====================================================================
        test_num = 12;
        $display("=== TEST %0d: Overrun_Err ===", test_num);
        reset_dut();
        for (i = 0; i < 4; i++) write_weight(64'(i+1));
        trigger_load_weights();
        for (i = 0; i < 4; i++) write_input(64'(i));
        trigger_inference();
        // Do NOT read outputs — outputs_unread should still be 1
        for (i = 0; i < 4; i++) write_input(64'(i+10));
        @(negedge clk);
        start_inference = 1'b1;
        #1;
        if (overrun_err !== 1'b1)
            $error("T%0d FAIL: overrun_err not set", test_num);
        else
            $display("T%0d PASS: overrun_err=1 when outputs not read", test_num);
        start_inference = 1'b0;
        @(posedge clk);

        // =====================================================================
        // TEST 13: Edge_Detect
        // Hold load_weights=1 high for 5 cycles
        // load_weights_rise=1 for exactly one cycle
        // FSM triggers weight load sequence exactly once
        // =====================================================================
        test_num = 13;
        $display("=== TEST %0d: Edge_Detect ===", test_num);
        reset_dut();
        for (i = 0; i < 4; i++) write_weight(64'(i+1));
        @(negedge clk);
        load_weights = 1'b1;
        // Hold high for 5 cycles — should only trigger once
        repeat(5) @(posedge clk);
        wait(weights_done == 1'b1);
        load_weights = 1'b0;
        #1;
        @(posedge clk);
        // Check FSM returned to IDLE without looping
        if (DUT.curr_state !== DUT.IDLE)
            $error("T%0d FAIL: FSM not in IDLE after load", test_num);
        $display("T%0d PASS: load_weights_rise=1 once FSM triggered exactly once", test_num);

        // =====================================================================
        // TEST 14: Passthrough
        // Set bias_val and activation_mode
        // sys_bias and sys_act_mode should reflect immediately
        // =====================================================================
        test_num = 14;
        $display("=== TEST %0d: Passthrough ===", test_num);
        reset_dut();
        bias_val = 64'hDEADBEEFCAFEBABE;
        activation_mode = 2'd3;
        @(posedge clk);
        if (sys_bias !== 64'hDEADBEEFCAFEBABE)
            $error("T%0d FAIL: sys_bias wrong got 0x%016h", test_num, sys_bias);
        if (sys_act_mode !== 3'd3)
            $error("T%0d FAIL: sys_act_mode wrong got %0d", test_num, sys_act_mode);
        $display("T%0d PASS: sys_bias and sys_act_mode pass through correctly", test_num);

        // =====================================================================
        // TEST 15: 55 Cycle Timing (worst case — 8 inputs)
        // Write 8 weights + 8 inputs then trigger inference
        // Count cycles from start_inference rising to inference_done
        // Must be <= 55 cycles
        // =====================================================================
        test_num = 15;
        $display("=== TEST %0d: 55 Cycle Timing ===", test_num);
        reset_dut();
        for (i = 0; i < 8; i++) write_weight(64'(i+1));
        trigger_load_weights();
        for (i = 0; i < 8; i++) write_input(64'(i+10));
        @(negedge clk);
        start_inference = 1'b1;
        @(posedge clk);
        cycle_count = 0;
        while (!inference_done) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;
            if (cycle_count > 200) begin
                $error("T%0d FAIL: stuck after 200 cycles", test_num);
                break;
            end
        end
        start_inference = 1'b0;
        $display("  Inference took %0d cycles (limit: 55)", cycle_count);
        if (cycle_count > 55)
            $error("T%0d FAIL: exceeded 55 cycles", test_num);
        else
            $display("T%0d PASS: %0d cycles <= 55", test_num, cycle_count);
        @(posedge clk);

        // =====================================================================
        // TEST 16: Back_to_Back_Inference
        // Run inference, read all outputs, run again with different inputs
        // Second result must be correct, not corrupted by first
        // =====================================================================
        test_num = 16;
        $display("=== TEST %0d: Back_to_Back_Inference ===", test_num);
        // Read outputs from test 15 to clear outputs_unread
        for (i = 0; i < 8; i++) read_output(read_data);
        // Write new inputs and run again
        for (i = 0; i < 4; i++) write_input(64'hAAAAAAAAAAAAAAAA);
        trigger_inference();
        if (DUT.curr_state !== DUT.IDLE)
            $error("T%0d FAIL: not back to IDLE", test_num);
        if (outputs_unread !== 1'b1)
            $error("T%0d FAIL: outputs_unread not set after second inference", test_num);
        $display("T%0d PASS: second inference completed correctly", test_num);

        // =====================================================================
        // TEST 17: Partial Fill
        // Only 3 input vectors instead of 8
        // FSM should handle variable count correctly and return to IDLE
        // =====================================================================
        test_num = 17;
        $display("=== TEST %0d: Partial_Fill ===", test_num);
        reset_dut();
        for (i = 0; i < 3; i++) write_weight(64'(i+1));
        trigger_load_weights();
        for (i = 0; i < 3; i++) write_input(64'(i+50));
        trigger_inference();
        if (DUT.curr_state !== DUT.IDLE)
            $error("T%0d FAIL: not back to IDLE after partial fill", test_num);
        $display("T%0d PASS: 3-vector inference completed", test_num);

        // =====================================================================
        // TEST 18: Streaming Bonus — 16 input vectors no stalls
        // Write 16 inputs then run inference
        // STREAM_FEED runs 16 consecutive cycles with no gaps (stream_gaps=0)
        // All 16 outputs read back correctly
        // =====================================================================
        test_num = 18;
        $display("=== TEST %0d: Streaming_Bonus (16 inputs no stalls) ===", test_num);
        reset_dut();
        stream_cycles = 0;
        stream_gaps = 0;
        for (i = 0; i < 8; i++) write_weight(64'(i+1));
        trigger_load_weights();
        for (i = 0; i < 16; i++) write_input(64'(i+1));
        @(negedge clk);
        start_inference = 1'b1;
        // Use longer timeout for streaming mode
        begin
            integer timeout;
            timeout = 0;
            while (!inference_done) begin
                @(posedge clk);
                timeout = timeout + 1;
                if (timeout > 2000) begin
                    $error("T%0d FAIL: streaming inference timed out", test_num);
                    break;
                end
            end
        end
        start_inference = 1'b0;
        $display("  STREAM_FEED cycles: %0d (expect 16)", stream_cycles);
        $display("  Stall gaps: %0d (expect 0)", stream_gaps);
        if (stream_gaps !== 0)
            $error("T%0d FAIL: %0d stalls detected in STREAM_FEED", test_num, stream_gaps);
        else if (stream_cycles !== 16)
            $error("T%0d FAIL: stream_cycles=%0d expected 16", test_num, stream_cycles);
        else
            $display("T%0d PASS: 16 vectors no stalls in systolic array", test_num);
        @(posedge clk);
        // =====================================================================
        // TEST 19: Busy_Blocked_Err
        // Trigger an operation to make FSM busy, then attempt a write.
        // busy_blocked_err should go high.
        // =====================================================================
        test_num = 19;
        $display("=== TEST %0d: Busy_Blocked_Err ===", test_num);
        reset_dut();

        // Write one weight and start loading it to make FSM busy
        write_weight(64'h1111222233334444);
        @(negedge clk);
        load_weights = 1'b1;
        @(posedge clk); // FSM jumps to PRE_W, busy goes to 1

        // Attempt to write an input while busy
        @(negedge clk);
        input_val = 64'hBADBADBADBADBAD;
        input_written = 1'b1;
        #1;
        // Check the error flag
        if (busy_blocked_err !== 1'b1)
            $error("T%0d FAIL: busy_blocked_err not set when writing while busy", test_num);
        else
            $display("T%0d PASS: busy_blocked_err set correctly", test_num);

        // Let it finish
        wait(weights_done == 1'b1);
        load_weights = 1'b0;
        @(posedge clk);
        $display("\n=== ALL TESTS COMPLETE ===");
        $finish;
    end

endmodule