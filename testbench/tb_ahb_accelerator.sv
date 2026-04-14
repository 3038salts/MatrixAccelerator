`timescale 1ns / 10ps

module tb_ahb_accelerator ();

    localparam CLK_PERIOD = 10; // 100 MHz
    localparam DATA_WIDTH = 8;  // 64-bit data bus (8 bytes)
    localparam ADDR_WIDTH = 10;

    logic clk, n_rst;

    // AHB signals
    logic hsel;
    logic [ADDR_WIDTH-1:0] haddr;
    logic [2:0] hsize;
    logic [1:0] htrans;
    logic [2:0] hburst;
    logic hwrite;
    logic [DATA_WIDTH*8-1:0] hwdata;
    logic [DATA_WIDTH*8-1:0] hrdata;
    logic hresp;
    logic hready;

    // DUT
    ahb_accelerator DUT (
        .clk(clk),
        .n_rst(n_rst),
        .hsel(hsel),
        .haddr(haddr),
        .htrans(htrans),
        .hburst(hburst),
        .hsize(hsize[1:0]),
        .hwrite(hwrite),
        .hwdata(hwdata),
        .hrdata(hrdata),
        .hresp(hresp),
        .hready(hready)
    );

    // AHB bus model
    ahb_model_updated #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) ahb_bus (
        .clk(clk),
        .hsel(hsel),
        .haddr(haddr),
        .hsize(hsize),
        .htrans(htrans),
        .hburst(hburst),
        .hwrite(hwrite),
        .hwdata(hwdata),
        .hrdata(hrdata),
        .hresp(hresp),
        .hready(hready)
    );

    // Clock
    always begin
        clk = 1'b0;
        #(CLK_PERIOD / 2);
        clk = 1'b1;
        #(CLK_PERIOD / 2);
    end

    // =========================================================================
    // AHB HELPER TASKS
    // =========================================================================
    // These use the ahb_model_updated built-in functions

    task reset_dut();
        n_rst = 1'b0;
        @(posedge clk);
        @(posedge clk);
        n_rst = 1'b1;
        @(posedge clk);
        @(posedge clk);
    endtask

    // Write 64-bit data to an address
    task ahb_write(input logic [ADDR_WIDTH-1:0] addr, input logic [63:0] data);
        ahb_bus.AHB_SET_ITEMS(1);
        ahb_bus.AHB_SET_ADDR(0, addr);
        ahb_bus.AHB_SET_DATA(0, data);
        ahb_bus.AHB_SET_TYPE(0, 2'b10); // NONSEQ
        ahb_bus.AHB_SET_SIZE(0, 3'd3);  // 8 bytes
        ahb_bus.AHB_SET_BURST(0, 3'd0); // SINGLE
        ahb_bus.AHB_SET_WRITE(0, 1'b1);
        ahb_bus.AHB_RUN();
        @(posedge clk);
    endtask

    // Read 64-bit data from an address
    task ahb_read(input logic [ADDR_WIDTH-1:0] addr, output logic [63:0] data);
        ahb_bus.AHB_SET_ITEMS(1);
        ahb_bus.AHB_SET_ADDR(0, addr);
        ahb_bus.AHB_SET_DATA(0, 64'd0);
        ahb_bus.AHB_SET_TYPE(0, 2'b10); // NONSEQ
        ahb_bus.AHB_SET_SIZE(0, 3'd3);  // 8 bytes
        ahb_bus.AHB_SET_BURST(0, 3'd0); // SINGLE
        ahb_bus.AHB_SET_WRITE(0, 1'b0);
        ahb_bus.AHB_RUN();
        @(posedge clk);
        data = hrdata;
    endtask

    // Write 8-bit data to an address
    task ahb_write_byte(input logic [ADDR_WIDTH-1:0] addr, input logic [7:0] data);
        ahb_bus.AHB_SET_ITEMS(1);
        ahb_bus.AHB_SET_ADDR(0, addr);
        ahb_bus.AHB_SET_DATA(0, {56'd0, data});
        ahb_bus.AHB_SET_TYPE(0, 2'b10);
        ahb_bus.AHB_SET_SIZE(0, 3'd0);  // 1 byte
        ahb_bus.AHB_SET_BURST(0, 3'd0);
        ahb_bus.AHB_SET_WRITE(0, 1'b1);
        ahb_bus.AHB_RUN();
        @(posedge clk);
    endtask

    // Read 8-bit data from an address
    task ahb_read_byte(input logic [ADDR_WIDTH-1:0] addr, output logic [7:0] data);
        ahb_bus.AHB_SET_ITEMS(1);
        ahb_bus.AHB_SET_ADDR(0, addr);
        ahb_bus.AHB_SET_DATA(0, 64'd0);
        ahb_bus.AHB_SET_TYPE(0, 2'b10);
        ahb_bus.AHB_SET_SIZE(0, 3'd0);  // 1 byte
        ahb_bus.AHB_SET_BURST(0, 3'd0);
        ahb_bus.AHB_SET_WRITE(0, 1'b0);
        ahb_bus.AHB_RUN();
        @(posedge clk);
        data = hrdata[7:0];
    endtask

    // Poll status register until a condition is met
    task poll_status_not_busy();
        logic [7:0] status;
        integer timeout;
        timeout = 0;
        do begin
            ahb_read_byte(10'h23, status);
            timeout = timeout + 1;
            if (timeout > 500) begin
                $error("TIMEOUT: status polling exceeded 500 reads");
                break;
            end
        end while (status[1]); // bit 1 = busy
    endtask

    task poll_status_done();
        logic [7:0] status;
        integer timeout;
        timeout = 0;
        do begin
            ahb_read_byte(10'h23, status);
            timeout = timeout + 1;
            if (timeout > 500) begin
                $error("TIMEOUT: status polling exceeded 500 reads");
                break;
            end
        end while (!status[0]); // bit 0 = output ready
    endtask

    // =========================================================================
    // TEST VARIABLES
    // =========================================================================
    integer i, test_num;
    logic [63:0] read_data;
    logic [7:0] status_byte;

    initial begin
        $dumpfile("tb_ahb_accelerator.vcd");
        $dumpvars(0, tb_ahb_accelerator);

        // =============================================================
        // TEST 1: Full end-to-end following spec pseudocode
        //         Identity weights, zero bias, identity activation
        //         Input = output expected
        // =============================================================
        test_num = 1;
        $display("\n=== TEST %0d: End-to-end identity (spec pseudocode flow) ===", test_num);
        reset_dut();

        // Step 1: Write 8 weight rows to weight register (0x00)
        // Identity matrix: row i has 1.0 (0x38) at position i, 0 elsewhere
        $display("Writing identity weight matrix...");
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});

        // Step 2: Set load_weights (control reg bit 1)
        $display("Setting load_weights...");
        ahb_write_byte(10'h22, 8'h02); // bit 1 = load weights

        // Step 3: Poll status until not busy
        $display("Polling for weights done...");
        poll_status_not_busy();
        $display("Weights loaded.");

        // Step 4: Write bias (all zeros)
        $display("Writing zero bias...");
        ahb_write(10'h10, 64'h0);

        // Step 5: Set activation mode to identity (value 2)
        $display("Setting identity activation...");
        ahb_write_byte(10'h24, 8'h02);

        // Step 6: Write 8 input vectors
        $display("Writing input vectors...");
        ahb_write(10'h08, {8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38}); // all 1.0
        ahb_write(10'h08, {8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40}); // all 2.0
        ahb_write(10'h08, {8'h44, 8'h44, 8'h44, 8'h44, 8'h44, 8'h44, 8'h44, 8'h44}); // all 3.0
        ahb_write(10'h08, {8'h48, 8'h48, 8'h48, 8'h48, 8'h48, 8'h48, 8'h48, 8'h48}); // all 4.0
        ahb_write(10'h08, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38}); // [1,0,0,0,0,0,0,0]
        ahb_write(10'h08, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00}); // [0,1,0,0,0,0,0,0]
        ahb_write(10'h08, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00}); // [0,0,1,0,0,0,0,0]
        ahb_write(10'h08, {8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00}); // [0,0,0,0,0,0,0,1]

        // Step 7: Start inference (control reg bit 0)
        $display("Starting inference...");
        ahb_write_byte(10'h22, 8'h01);

        // Step 8: Poll until done
        $display("Polling for inference done...");
        poll_status_done();
        $display("Inference complete.");

        // Step 9: Read outputs
        $display("Reading outputs (identity weights → output should equal input):");
        $display("  Expected output[0] = all 1.0 = 0x3838383838383838");
        for (i = 0; i < 8; i++) begin
            ahb_read(10'h18, read_data);
            $display("  output[%0d] = 0x%016h", i, read_data);
        end

        // Check error register
        ahb_read(10'h20, read_data);
        $display("Error register = 0x%04h (should be 0x0000)", read_data[15:0]);

        // =============================================================
        // TEST 2: Scalar weights (all 2.0), verify multiply-accumulate
        // =============================================================
        test_num = 2;
        $display("\n=== TEST %0d: All 2.0 weights, single input of all 1.0 ===", test_num);
        $display("=== Expected: each output = sum(2.0*1.0 × 8) = 16.0 = 0x58 ===");
        reset_dut();

        // Write 8 rows of all 2.0 weights
        for (i = 0; i < 8; i++) begin
            ahb_write(10'h00, {8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40});
        end

        // Load weights
        ahb_write_byte(10'h22, 8'h02);
        poll_status_not_busy();

        // Bias = 0, activation = identity
        ahb_write(10'h10, 64'h0);
        ahb_write_byte(10'h24, 8'h02);

        // Single input: all 1.0
        ahb_write(10'h08, {8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38});

        // Start inference
        ahb_write_byte(10'h22, 8'h01);
        poll_status_done();

        ahb_read(10'h18, read_data);
        $display("  output[0] = 0x%016h (expect all 0x58)", read_data);

        // =============================================================
        // TEST 3: ReLU activation
        // =============================================================
        test_num = 3;
        $display("\n=== TEST %0d: ReLU activation with negative inputs ===", test_num);
        reset_dut();

        // Identity weights
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write_byte(10'h22, 8'h02);
        poll_status_not_busy();

        ahb_write(10'h10, 64'h0);
        ahb_write_byte(10'h24, 8'h00); // ReLU activation

        // Input with mix of positive (0x38=1.0) and negative (0xB8=-1.0)
        ahb_write(10'h08, {8'hB8, 8'hB8, 8'hB8, 8'hB8, 8'h38, 8'h38, 8'h38, 8'h38});

        ahb_write_byte(10'h22, 8'h01);
        poll_status_done();

        ahb_read(10'h18, read_data);
        $display("  output = 0x%016h", read_data);
        $display("  Expected: positive values pass through, negatives become 0");

        // =============================================================
        // TEST 4: Partial fill (fewer than 8 vectors)
        // =============================================================
        test_num = 4;
        $display("\n=== TEST %0d: Partial fill (3 inputs) ===", test_num);
        reset_dut();

        // Identity weights
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write_byte(10'h22, 8'h02);
        poll_status_not_busy();

        ahb_write(10'h10, 64'h0);
        ahb_write_byte(10'h24, 8'h02); // identity

        // Only 3 inputs
        ahb_write(10'h08, {8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38});
        ahb_write(10'h08, {8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40});
        ahb_write(10'h08, {8'h44, 8'h44, 8'h44, 8'h44, 8'h44, 8'h44, 8'h44, 8'h44});

        ahb_write_byte(10'h22, 8'h01);
        poll_status_done();

        $display("Reading 3 outputs:");
        for (i = 0; i < 3; i++) begin
            ahb_read(10'h18, read_data);
            $display("  output[%0d] = 0x%016h", i, read_data);
        end

        // =============================================================
        // TEST 5: Bias addition
        // =============================================================
        test_num = 5;
        $display("\n=== TEST %0d: Bias addition ===", test_num);
        $display("=== Identity weights, input=1.0, bias=1.0 → output=2.0 ===");
        reset_dut();

        // Identity weights (reuse same pattern)
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h00, 8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write(10'h00, {8'h38, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00});
        ahb_write_byte(10'h22, 8'h02);
        poll_status_not_busy();

        // Bias = all 1.0
        ahb_write(10'h10, {8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38});
        ahb_write_byte(10'h24, 8'h02); // identity

        // Input: all 1.0
        ahb_write(10'h08, {8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38, 8'h38});

        ahb_write_byte(10'h22, 8'h01);
        poll_status_done();

        ahb_read(10'h18, read_data);
        $display("  output = 0x%016h (expect all 0x40 = 2.0)", read_data);

        // =============================================================
        // TEST 6: Back-to-back operations
        // =============================================================
        test_num = 6;
        $display("\n=== TEST %0d: Back-to-back inference operations ===", test_num);
        // Don't reset — reuse weights from test 5

        // Second inference with different input
        ahb_write(10'h10, 64'h0); // zero bias this time
        ahb_write(10'h08, {8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40, 8'h40}); // all 2.0

        ahb_write_byte(10'h22, 8'h01);
        poll_status_done();

        ahb_read(10'h18, read_data);
        $display("  output = 0x%016h (expect all 0x40 = 2.0, identity weights)", read_data);

        // =============================================================
        // TEST 7: Error register check
        // =============================================================
        test_num = 7;
        $display("\n=== TEST %0d: Error register ===", test_num);
        reset_dut();

        ahb_read(10'h20, read_data);
        $display("  Error reg after reset = 0x%04h (expect 0x0000)", read_data[15:0]);

        $display("\n=== ALL AHB TESTS COMPLETE ===");
        $finish;
    end

endmodule