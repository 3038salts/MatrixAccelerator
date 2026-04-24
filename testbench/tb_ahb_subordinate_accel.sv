`timescale 1ns / 10ps
/* verilator coverage_off */

module tb_ahb_subordinate_accel ();

    localparam CLK_PERIOD = 10ns;
    localparam TIMEOUT = 1000;

    //burst types
    localparam BURST_SINGLE = 3'd0;
    localparam BURST_INCR = 3'd1;
    localparam BURST_WRAP4 = 3'd2;
    localparam BURST_INCR4 = 3'd3;
    localparam BURST_WRAP8 = 3'd4;
    localparam BURST_INCR8 = 3'd5;
    localparam BURST_WRAP16 = 3'd6;
    localparam BURST_INCR16 = 3'd7;

    localparam COLNRM = "\x1B[0m";
    localparam COLRED = "\x1B[31m";
    localparam COLGRN = "\x1B[32m";
    localparam COLCYA = "\x1B[36m";

    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars;
    end

    logic clk, n_rst;

    // clockgen
    always begin
        clk = 0;
        #(CLK_PERIOD / 2.0);
        clk = 1;
        #(CLK_PERIOD / 2.0);
    end

    logic hsel;
    logic [9:0] haddr;
    logic [2:0] hsize;
    logic [2:0] hburst;
    logic [1:0] htrans;
    logic hwrite;
    logic [63:0] hwdata;
    logic [63:0] hrdata;
    logic hresp;
    logic hready;
    logic busy;
    logic busy_blocked;
    logic inference_done;
    logic weights_done;
    logic weight_written;
    logic input_written;
    logic output_read;
    logic buffer_occ_err;
    logic overrun_err;
    logic [1:0] infnan;
    logic [63:0] accel_output;
    logic [63:0] weight_val;
    logic [63:0] input_val;
    logic [63:0] bias_val;
    logic [1:0] activation_mode;
    logic start_inference;
    logic load_weights;
    logic output_ready;
    logic [63:0] data [];

    task reset_dut;
    begin
        n_rst = 0;
        @(posedge clk);
        @(posedge clk);
        @(negedge clk);
        n_rst = 1;
        @(posedge clk);
        @(posedge clk);
    end
    endtask

    task check_output64;
        input string test_name;
        input logic [63:0] expected;
        input logic [63:0] actual;
    begin
        if (expected == actual)
            $write("%sPassed %s: %s", COLGRN, COLNRM, test_name);
        else
            $write("%sFailed %s: %s expected %h got %h: ", COLRED, COLNRM, test_name, expected, actual);
    end
    endtask

    task check_output2;
        input string test_name;
        input logic [1:0] expected;
        input logic [1:0] actual;
    begin
        if (expected == actual)
            $write("%sPassed %s: %s", COLGRN, COLNRM, test_name);
        else
            $write("%sFailed %s: %s expected %h got %h: ", COLRED, COLNRM, test_name, expected, actual);
    end
    endtask

    task check_bit;
        input string test_name;
        input logic [63:0] expected;
        input logic [63:0] actual;
    begin
        if (expected == actual)
            $write("%sPassed %s: %s", COLGRN, COLNRM, test_name);
        else
            $write("%sFailed %s: %s expected %h got %h: ", COLRED, COLNRM, test_name, expected, actual);
    end
    endtask

    ahb_model_updated #(.DATA_WIDTH(8), .ADDR_WIDTH(10)) BFM (
        .clk(clk), .hsel(hsel), .haddr(haddr), .hsize(hsize), .htrans(htrans), .hburst(hburst), .hwrite(hwrite), .hwdata(hwdata), .hrdata(hrdata), .hresp(hresp), .hready(hready)
    );

    ahb_subordinate_accel DUT(
        .clk(clk), 
        .n_rst(n_rst),
        .hsel(hsel),
        .haddr(haddr),
        .htrans(htrans),
        .hburst(hburst),
        .hsize(hsize[1:0]),
        .hwrite(hwrite),
        .hwdata(hwdata),
        .busy(busy),
        .inference_done(inference_done),
        .weights_done(weights_done),
        .buffer_occ_err(buffer_occ_err),
        .overrun_err(overrun_err),
        .infnan(infnan),
        .accel_output(accel_output),
        .hrdata(hrdata),
        .hresp(hresp),
        .hready(hready),
        .weight_val(weight_val),
        .input_val(input_val),
        .bias_val(bias_val),
        .activation_mode(activation_mode),
        .start_inference(start_inference),
        .load_weights(load_weights),
        .output_ready(output_ready),
        .weight_written(weight_written),
        .input_written(input_written),
        .output_read(output_read)
    );

    always_ff @(posedge clk, negedge n_rst) begin
        if (!n_rst)
            output_ready <= 1'b0;
        else if (inference_done)
            output_ready <= 1'b1;
        else if (output_read)
            output_ready <= 1'b0;
    end


    // bus model tasks
    task reset_model;
        BFM.reset_model();
    endtask
    
    task enqueue_read;
        input logic [9:0] addr;
        input logic [1:0] size;
        input logic [63:0] exp_data;
        logic [63:0] data[];
    begin
        data = new[1];
        data[0] = exp_data;
        BFM.enqueue_transaction(1'b1, 1'b0, addr, data, 1'b0, {1'b0, size}, 3'b0, 1'b1);
    end
    endtask

    task enqueue_poll;
        input logic [9:0] addr;
        input logic [1:0] size;
        logic [63:0] data[];
    begin
        data = new[1];
        data[0] = 64'hX;
        BFM.enqueue_transaction(1'b1, 1'b0, addr, data, 1'b0, {1'b0, size}, 3'b0, 1'b0);
    end
    endtask

    task poll_until;
        input logic [9:0] addr;
        input logic [1:0] size;
        input logic [63:0] expected;
        int i;
    begin
        for (i = 0; i < TIMEOUT; i++) begin
            enqueue_poll(addr, size);
            execute_transactions(1);
            if (BFM.get_last_read() == expected) break;
        end
        if (i >= TIMEOUT) begin
            $error("Bus polling timeout.");
        end
    end
    endtask 

    task enqueue_write;
        input logic [9:0] addr;
        input logic [1:0] size;
        input logic [63:0] wdata;
        logic [63:0] data[];
    begin 
        data = new[1];
        data[0] = wdata;
        BFM.enqueue_transaction(1'b1, 1'b1, addr, data, 1'b0, {1'b0, size}, 3'b0, 1'b0);
    end
    endtask

    task enqueue_error_write;
        input logic [9:0] addr;
        input logic [1:0] size;
        input logic [63:0] wdata;
        logic [63:0] data [];
    begin
        data = new[1];
        data[0] = wdata;
        BFM.enqueue_transaction(1'b1, 1'b1, addr, data, 1'b1, {1'b0, size}, 3'b0, 1'b0);
    end
    endtask

    task enqueue_error_read;
        input logic [9:0] addr;
        input logic [1:0] size;
        logic [63:0] data [];
    begin
        data = new[1];
        data[0] = 64'h0;
        BFM.enqueue_transaction(1'b1, 1'b0, addr, data, 1'b1, {1'b0, size}, 3'b0, 1'b0);
    end
    endtask

    task enqueue_burst_write;
        input logic [9:0] base_addr;
        input logic [1:0] size;
        input logic [2:0] burst;
        input logic [63:0] data [];
    begin
        BFM.enqueue_transaction(1'b1, 1'b1, base_addr, data, 1'b0, {1'b0, size}, burst, 1'b0);
    end
    endtask

    task enqueue_burst_read;
        input logic [9:0] base_addr;
        input logic [1:0] size;
        input logic [2:0] burst;
        input logic [63:0] data [];
    begin
        BFM.enqueue_transaction(1'b1, 1'b0, base_addr, data, 1'b0, {1'b0, size}, burst, 1'b1);
    end
    endtask

    task execute_transactions;
        input int number_transacts;
    begin
        BFM.run_transactions(number_transacts);
    end
    endtask
    
    task finish_transactions;
        BFM.wait_done();
    endtask

    //Pulse tasks
    task pulse_inference_done;
        input logic [63:0] result;
    begin
        accel_output = result;
        inference_done = 1'b1;
        @(posedge clk);
        @(negedge clk);
        inference_done = 1'b0;
    end
    endtask

    task pulse_weights_done;
    begin
        weights_done = 1'b1;
        @(posedge clk);
        @(negedge clk);
        weights_done = 1'b0;
    end
    endtask

    initial begin
        busy = 1'b0;
        inference_done = 1'b0;
        weights_done = 1'b0;
        buffer_occ_err = 1'b0;
        infnan = 2'b00;
        accel_output = 64'h0;
        overrun_err = 1'b0;

        reset_dut();
        reset_model();

        //reset checks
        $write("RESET CHECKS");
        check_output64("weight register reset", 64'h0, weight_val);
        check_output64("input register reset", 64'h0, input_val);
        check_output64("bias register reset", 64'h0, bias_val);
        check_bit("output_ready reset", 1'b0, output_ready);
        check_bit("start_inference reset", 1'b0, output_ready);
        check_bit("load_weights reset", 1'b0, output_ready);
        check_output2("activation mode reset", 2'b00, activation_mode);

        //Weight register
        $write("WEIGHT REG TESTS");
        //write
        enqueue_write(10'h00, 2'd3, 64'hCAFECAFECAFECAFE);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output64("weight 64-bit write", 64'hCAFECAFECAFECAFE, weight_val);

        //byte write
        enqueue_write(10'h00, 2'd0, 64'h00000000000000AA);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output64("weight byte write", 64'h00000000000000AA, weight_val);

        //Input register
        $write("INPUT REG TESTS");
        //write
        enqueue_write(10'h08, 2'd3, 64'h0123012301230123);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output64("input 64-bit write", 64'h0123012301230123, input_val);

        //byte write
        enqueue_write(10'h08, 2'd0, 64'h00000000000000BB);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output64("input byte write", 64'h00000000000000BB, input_val);

        //Bias register
        $write("BIAS REG TESTS");

        //Write and read 
        enqueue_write(10'h10, 2'd3, 64'hABCDABCDABCD0123);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output64("bias 64-bit write", 64'hABCDABCDABCD0123, bias_val);

        enqueue_read(10'h10, 2'd3, 64'hABCDABCDABCD0123);
        execute_transactions(1);
        finish_transactions();

        //halfword write, offset 2
        enqueue_write(10'h12, 2'd1, 64'h0000000000001234);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output64("bias halfword write, offset 2", 64'hABCDABCD12340123, bias_val);

        //Activation control register
        $write("ACTIVATION REG TESTS");

        enqueue_write(10'h24, 2'd0, 64'h0);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output2("ReLU activation", 2'd0, activation_mode);

        enqueue_write(10'h24, 2'd0, 64'h1);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output2("Binary activation", 2'd1, activation_mode);

        enqueue_write(10'h24, 2'd0, 64'h2);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output2("Identity activation", 2'd2, activation_mode);

        enqueue_write(10'h24, 2'd0, 64'h3);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output2("Leaky ReLU activation", 2'd3, activation_mode);

        //Control register
        $write("CONTROL REG TESTS");

        //set, then clear load_weights
        enqueue_write(10'h22, 2'd0, 64'h2);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_output2("load_weights set", 1'b1, load_weights);
        pulse_weights_done();
        check_bit("load_weights cleared by weights_done", 1'b0, load_weights);

        //set, then clear start_inference
        enqueue_write(10'h22, 2'd0, 64'h1);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_bit("start_inference set", 1'b1, start_inference);
        pulse_inference_done(64'hCAFECAFECAFECAFE);
        check_bit("start_inference cleared by inference_done", 1'b0, start_inference);
        check_bit("output_ready set by inference_done", 1'b1, output_ready);

        //Output register
        $write("OUTPUT REG TESTS");
        enqueue_read(10'h18, 2'd3, 64'hCAFECAFECAFECAFE);
        execute_transactions(1);
        finish_transactions();
        @(negedge clk);
        check_bit("output_ready cleared after read", 1'b0, output_ready);

        //Status register
        $write("STATUS REG TESTS");
        
        busy = 1'b0;
        enqueue_read(10'h23, 2'd0, 64'h0);
        execute_transactions(1);
        finish_transactions();
        
        busy = 1'b1;
        enqueue_read(10'h23, 2'd0, 64'h2);
        execute_transactions(1);
        finish_transactions();

        busy = 1'b0;

        //set output_ready w/ inference_done, then check status
        enqueue_write(10'h22, 2'd0, 64'h1);
        execute_transactions(1);
        finish_transactions();
        pulse_inference_done(64'hAAAABBBBCCCCDDDD);
        enqueue_read(10'h23, 2'd0, 64'h1);
        execute_transactions(1);
        finish_transactions();

        //Overrun error 
        $write("OVERRUN TESTS");
        enqueue_write(10'h22, 2'd0, 64'h1);
        execute_transactions(1);
        finish_transactions();
        pulse_inference_done(64'hAAAABBBBCCCCDDDD);

        //controller asserts overrun_err 
        overrun_err = 1'b1;
        enqueue_write(10'h22, 2'd0, 64'h1);
        execute_transactions(1);
        finish_transactions();
        overrun_err = 1'b0;

        enqueue_read(10'h20, 2'd0, 64'h2); //first read sees overrun bit[1]
        execute_transactions(1); finish_transactions();

        enqueue_read(10'h20, 2'd0, 64'h0); //second read cleared
        execute_transactions(1); finish_transactions();

        //making sure later tests start clean
        enqueue_read(10'h18, 2'd3, 64'hAAAABBBBCCCCDDDD);
        execute_transactions(1); finish_transactions();
        @(posedge clk);
        @(negedge clk);

        //Busy Blocking
        $write("BUSY BLOCKING TESTS");

        busy = 1'b1;
        enqueue_error_write(10'h00, 2'd3, 64'hCAFE);
        execute_transactions(1); finish_transactions();
        @(negedge clk);
        check_bit("busy_blocked error bit set", 1'b1, DUT.regs[32][3]);

        enqueue_read(10'h23, 2'd0, 64'h2);
        execute_transactions(1); finish_transactions();

        busy = 1'b0;

        enqueue_read(10'h20, 2'd0, 64'h8);
        execute_transactions(1); finish_transactions();

        enqueue_read(10'h20, 2'd0, 64'h0);
        execute_transactions(1); finish_transactions();

        //Access error tests, size/alignment ERRORS
        $write("ACCESS ERROR TESTS");

        //write to read-only regs
        enqueue_error_write(10'h18, 2'd3, 64'hDECA);
        execute_transactions(1); finish_transactions();

        enqueue_error_write(10'h20, 2'd0, 64'hDECA);
        execute_transactions(1); finish_transactions();

        enqueue_error_write(10'h23, 2'd0, 64'hDECA);
        execute_transactions(1); finish_transactions();

        //read from write-only regs
        enqueue_error_read(10'h00, 2'd0);
        execute_transactions(1); finish_transactions();

        enqueue_error_read(10'h08, 2'd0);
        execute_transactions(1); finish_transactions();

        //illegal address
        enqueue_error_read(10'h30, 2'd0);
        execute_transactions(1); finish_transactions();

        $write ("SIZE AND ALIGNMENT ERROR TESTS");
        //misaligned 16-bit
        enqueue_error_write(10'h11, 2'd1, 64'h0);
        execute_transactions(1); finish_transactions();

        //bias spill past 0x17
        enqueue_error_write(10'h17, 2'd1, 64'h0);
        execute_transactions(1); finish_transactions();

        //control register -- size error
        enqueue_error_write(10'h22, 2'd1, 64'h0);
        execute_transactions(1); finish_transactions();

        //activation register -- size error
        enqueue_error_write(10'h24, 2'd1, 64'h0);
        execute_transactions(1); finish_transactions();

        //burst: INCR4 write to bias
        $write("INCR4 WRITE TO BIAS");
        enqueue_write(10'h10, 2'd3, 64'h0);
        execute_transactions(1); finish_transactions();

        data = new[4];
        data[0] = 64'hAA;
        data[1] = 64'hBB;
        data[2] = 64'hCC;
        data[3] = 64'hDD;
        enqueue_burst_write(10'h10, 2'd0, BURST_INCR4, data);
        execute_transactions(4); finish_transactions();
        @(negedge clk);
        check_output64("INCR4 bias bytes written", 64'h00000000DDCCBBAA, bias_val[31:0]);
        
        //burst: INCR write to bias, variable length
        $write("VARIABLE LENGTH INCR WRITES");
        enqueue_write(10'h10, 2'd3, 64'h0);
        execute_transactions(1); finish_transactions();

        data = new[3];
        data[0] = 64'h11;
        data[1] = 64'h22;
        data[2] = 64'h33;
        enqueue_burst_write(10'h10, 2'd0, BURST_INCR, data);
        execute_transactions(4); finish_transactions();
        @(negedge clk);
        check_output64("INCR 3 bytes", 64'h0000000000332211, bias_val[47:0]);

        //burst: WRAP4 read
        $write("WRAP4 READ FROM BIAS");
        enqueue_write(10'h10, 2'd3, 64'h0807060504030201);
        execute_transactions(1); finish_transactions();

        data = new[8];
        data[0] = 64'h03;
        data[1] = 64'h04;
        data[2] = 64'h01;
        data[3] = 64'h02;
        enqueue_burst_write(10'h10, 2'd0, BURST_WRAP4, data);
        execute_transactions(4); finish_transactions(); 

        //burst: INCR8 write
        $write("INCR8 WRITE TO BIAS");
        enqueue_write(10'h10, 2'd3, 64'h0);
        execute_transactions(1); finish_transactions();

        data = new[8];
        data[0] = 64'h10; 
        data[1] = 64'h11;
        data[2] = 64'h12;
        data[3] = 64'h13;
        data[4] = 64'h14;
        data[5] = 64'h15;
        data[6] = 64'h16;
        data[7] = 64'h17;
        enqueue_burst_write(10'h10, 2'd0, BURST_INCR8, data);
        execute_transactions(8); finish_transactions(); 
        @(negedge clk);
        check_output64("INCR8 all 8 bias bytes", 64'h1716151413121110, bias_val);
        $finish;
    end
endmodule

/* verilator coverage_on */

