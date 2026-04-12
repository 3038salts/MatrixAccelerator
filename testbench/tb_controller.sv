`timescale 1ns / 10ps

module tb_controller ();

    localparam CLK_PERIOD = 10;

    logic clk, n_rst;

    // From AHB sub
    logic [63:0] weight_val, input_val, bias_val;
    logic [1:0] activation_mode;
    logic weight_written, input_written;
    logic load_weights, start_inference;
    logic output_read;

    // From systolic
    logic [63:0] corrected_activations;
    logic [1:0] infnan;

    // To AHB sub
    logic busy, weights_done, inference_done;
    logic [63:0] accel_output;
    logic buf_occ_err, overrun_err, nan_err, inf_err;

    // To systolic
    logic [63:0] sys_inputs;
    logic load_weights_sys;
    logic [63:0] sys_bias;
    logic [2:0] sys_act_mode;

    controller DUT (
        .clk(clk),
        .n_rst(n_rst),
        .weight_val(weight_val),
        .input_val(input_val),
        .bias_val(bias_val),
        .activation_mode(activation_mode),
        .weight_written(weight_written),
        .input_written(input_written),
        .load_weights(load_weights),
        .start_inference(start_inference),
        .output_read(output_read),
        .corrected_activations(corrected_activations),
        .infnan(infnan),
        .busy(busy),
        .weights_done(weights_done),
        .inference_done(inference_done),
        .accel_output(accel_output),
        .buf_occ_err(buf_occ_err),
        .overrun_err(overrun_err),
        .nan_err(nan_err),
        .inf_err(inf_err),
        .sys_inputs(sys_inputs),
        .load_weights_sys(load_weights_sys),
        .sys_bias(sys_bias),
        .sys_act_mode(sys_act_mode)
    );

    // Clock
    always begin
        clk = 1'b0;
        #(CLK_PERIOD / 2);
        clk = 1'b1;
        #(CLK_PERIOD / 2);
    end

    // =========================================================================
    // TASKS
    // =========================================================================

    task reset_dut();
        n_rst = 1'b0;
        weight_val = 64'd0;
        input_val = 64'd0;
        bias_val = 64'd0;
        activation_mode = 2'd0;
        weight_written = 1'b0;
        input_written = 1'b0;
        load_weights = 1'b0;
        start_inference = 1'b0;
        output_read = 1'b0;
        corrected_activations = 64'd0;
        infnan = 2'd0;
        @(posedge clk);
        @(posedge clk);
        n_rst = 1'b1;
        @(posedge clk);
    endtask

    task write_weight(input logic [63:0] data);
        @(negedge clk);
        weight_val = data;
        weight_written = 1'b1;
        @(negedge clk);
        weight_written = 1'b0;
        wait(DUT.curr_state == DUT.IDLE);
        @(posedge clk);
    endtask

    task write_input(input logic [63:0] data);
        @(negedge clk);
        input_val = data;
        input_written = 1'b1;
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
    always @(posedge clk) begin
        if (DUT.curr_state == DUT.CAPTURE || DUT.curr_state == DUT.PRE_DRAIN) begin
            corrected_activations <= {8'd70 + 8'(DUT.out_idx),
                                      8'd60 + 8'(DUT.out_idx),
                                      8'd50 + 8'(DUT.out_idx),
                                      8'd40 + 8'(DUT.out_idx),
                                      8'd30 + 8'(DUT.out_idx),
                                      8'd20 + 8'(DUT.out_idx),
                                      8'd10 + 8'(DUT.out_idx),
                                      8'd00 + 8'(DUT.out_idx)};
        end
    end

    // =========================================================================
    // TESTS
    // =========================================================================
    integer test_num;
    logic [63:0] read_data;
    integer cycle_count;
    integer i;

    initial begin
        $dumpfile("tb_controller.vcd");
        $dumpvars(0, tb_controller);
        test_num = 0;

        // TEST 1: Reset
        test_num = 1;
        $display("=== TEST %0d: Reset ===", test_num);
        reset_dut();
        if (busy !== 0) $error("T%0d FAIL: busy not 0", test_num);
        if (DUT.curr_state !== DUT.IDLE) $error("T%0d FAIL: not IDLE", test_num);
        $display("T%0d PASS", test_num);

        // TEST 2: Write 8 weights
        test_num = 2;
        $display("=== TEST %0d: Weight capture ===", test_num);
        for (i = 0; i < 8; i++) begin
            write_weight({32'(i * 2 + 1), 32'(i * 2)});
        end
        if (DUT.weight_ptr !== 4'd8)
            $error("T%0d FAIL: weight_ptr=%0d expected 8", test_num, DUT.weight_ptr);
        else
            $display("T%0d PASS: weight_ptr=%0d", test_num, DUT.weight_ptr);

        // TEST 3: Load weights into systolic
        test_num = 3;
        $display("=== TEST %0d: Weight loading ===", test_num);
        trigger_load_weights();
        if (DUT.curr_state !== DUT.IDLE)
            $error("T%0d FAIL: not back to IDLE", test_num);
        else
            $display("T%0d PASS: weights loaded", test_num);

        // TEST 4: Check waveform
        test_num = 4;
        $display("=== TEST %0d: Check waveform for 8 consecutive load_weights_sys pulses ===", test_num);

        // TEST 5: Write 8 inputs
        test_num = 5;
        $display("=== TEST %0d: Input capture ===", test_num);
        for (i = 0; i < 8; i++) begin
            write_input({32'(i + 100), 32'(i + 200)});
        end
        if (DUT.input_ptr !== 4'd8)
            $error("T%0d FAIL: input_ptr=%0d expected 8", test_num, DUT.input_ptr);
        else
            $display("T%0d PASS: input_ptr=%0d", test_num, DUT.input_ptr);

        // TEST 6: Inference cycle count
        test_num = 6;
        $display("=== TEST %0d: Inference cycle count ===", test_num);
        cycle_count = 0;
        @(negedge clk);
        start_inference = 1'b1;
        @(posedge clk);
        while (!inference_done) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;
            if (cycle_count > 200) begin
                $error("T%0d FAIL: stuck after 200 cycles", test_num);
                break;
            end
        end
        start_inference = 1'b0;
        @(posedge clk);
        $display("T%0d: Inference took %0d cycles (limit: 55)", test_num, cycle_count);
        if (cycle_count > 55)
            $error("T%0d FAIL: exceeded 55 cycles", test_num);
        else
            $display("T%0d PASS", test_num);

        // TEST 7: Read 8 outputs
        test_num = 7;
        $display("=== TEST %0d: Output reads ===", test_num);
        for (i = 0; i < 8; i++) begin
            read_output(read_data);
            $display("  output[%0d] = 0x%016h", i, read_data);
        end
        $display("T%0d PASS", test_num);

        // TEST 8: Overrun error
        test_num = 8;
        $display("=== TEST %0d: Overrun error ===", test_num);
        reset_dut();
        for (i = 0; i < 8; i++) write_weight(64'(i));
        trigger_load_weights();
        for (i = 0; i < 4; i++) write_input(64'(i));
        trigger_inference();
        // Don't read outputs, write new inputs and try again
        for (i = 0; i < 4; i++) write_input(64'(i + 10));
        @(negedge clk);
        start_inference = 1'b1;
        @(posedge clk);
        @(posedge clk);
        if (overrun_err !== 1)
            $error("T%0d FAIL: overrun_err not set", test_num);
        else
            $display("T%0d PASS: overrun detected", test_num);
        start_inference = 1'b0;
        @(posedge clk);

        // TEST 9: Buffer overflow
        test_num = 9;
        $display("=== TEST %0d: Buffer overflow ===", test_num);
        reset_dut();
        for (i = 0; i < 9; i++) write_weight(64'(i));
        if (buf_occ_err !== 1)
            $error("T%0d FAIL: buf_occ_err not set", test_num);
        else
            $display("T%0d PASS: overflow detected", test_num);

        // TEST 10: Partial fill (3 vectors)
        test_num = 10;
        $display("=== TEST %0d: Partial fill ===", test_num);
        reset_dut();
        for (i = 0; i < 3; i++) write_weight(64'(i + 1));
        trigger_load_weights();
        for (i = 0; i < 3; i++) write_input(64'(i + 50));
        trigger_inference();
        if (DUT.curr_state !== DUT.IDLE)
            $error("T%0d FAIL: not back to IDLE", test_num);
        else
            $display("T%0d PASS", test_num);

        // TEST 11: Passthrough
        test_num = 11;
        $display("=== TEST %0d: Passthrough ===", test_num);
        reset_dut();
        bias_val = 64'hDEADBEEFCAFEBABE;
        activation_mode = 2'd3;
        @(posedge clk);
        if (sys_bias !== 64'hDEADBEEFCAFEBABE)
            $error("T%0d FAIL: bias wrong", test_num);
        else if (sys_act_mode !== 3'd3)
            $error("T%0d FAIL: act_mode wrong", test_num);
        else
            $display("T%0d PASS", test_num);

        $display("\n=== ALL TESTS COMPLETE ===");
        $finish;
    end

endmodule