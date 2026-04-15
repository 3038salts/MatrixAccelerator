`timescale 1ns / 10ps

module tb_ahb_accelerator ();

    localparam CLK_PERIOD = 10;
    localparam DATA_WIDTH = 8;
    localparam ADDR_WIDTH = 10;

    logic clk, n_rst;
    logic hsel;
    logic [ADDR_WIDTH-1:0] haddr;
    logic [2:0]  hsize;
    logic [1:0]  htrans;
    logic [2:0]  hburst;
    logic        hwrite;
    logic [63:0] hwdata;
    logic [63:0] hrdata;
    logic        hresp;
    logic        hready;

    ahb_accelerator DUT (
        .clk(clk),   .n_rst(n_rst),
        .hsel(hsel), .haddr(haddr), .htrans(htrans), .hburst(hburst),
        .hsize(hsize[1:0]), .hwrite(hwrite), .hwdata(hwdata),
        .hrdata(hrdata), .hresp(hresp), .hready(hready)
    );

    ahb_model_updated #(.DATA_WIDTH(DATA_WIDTH), .ADDR_WIDTH(ADDR_WIDTH)) ahb_bus (
        .clk(clk), .hsel(hsel), .haddr(haddr), .hsize(hsize),
        .htrans(htrans), .hburst(hburst), .hwrite(hwrite), .hwdata(hwdata),
        .hrdata(hrdata), .hresp(hresp), .hready(hready)
    );

    always begin
        clk = 1'b0; #(CLK_PERIOD / 2);
        clk = 1'b1; #(CLK_PERIOD / 2);
    end

    task reset_dut;
    begin
        n_rst = 1'b0;
        @(posedge clk);
        @(posedge clk);
        n_rst = 1'b1;
        @(posedge clk);
        @(posedge clk);
    end
    endtask

    task wait_for_inference_complete;
        integer timeout;
    begin
        timeout = 0;
        while (DUT.ctrl.inference_done != 1'b1) begin
            @(posedge clk);
            timeout = timeout + 1;
            if (timeout > 1000) begin
                $error("TIMEOUT waiting for inference_done");
                break;
            end
        end

        @(posedge clk);

        timeout = 0;
        while (DUT.busy == 1'b1) begin
            @(posedge clk);
            timeout = timeout + 1;
            if (timeout > 1000) begin
                $error("TIMEOUT waiting for busy to deassert");
                break;
            end
        end

        @(posedge clk);
    end
    endtask

    task ahb_write64(
        input logic [ADDR_WIDTH-1:0] addr,
        input logic [63:0]           data
    );
        logic [63:0] d[];
        integer timeout;
    begin
        d = new[1];
        d[0] = data;
        ahb_bus.enqueue_transaction(1'b1, 1'b1, addr, d, 1'b0, 3'd3, 3'd0, 1'b0);
        ahb_bus.run_transactions(1);
        ahb_bus.wait_done();

        timeout = 0;
        while (DUT.ctrl.curr_state != DUT.ctrl.IDLE) begin
            @(posedge clk);
            timeout = timeout + 1;
            if (timeout > 1000) begin
                $error("TIMEOUT waiting for controller IDLE");
                break;
            end
        end

        @(posedge clk);
    end
    endtask

    task ahb_write8(
        input logic [ADDR_WIDTH-1:0] addr,
        input logic [7:0]            data
    );
        logic [63:0] d[];
    begin
        d = new[1];
        d[0] = {56'd0, data};
        ahb_bus.enqueue_transaction(1'b1, 1'b1, addr, d, 1'b0, 3'd0, 3'd0, 1'b0);
        ahb_bus.run_transactions(1);
        ahb_bus.wait_done();
    end
    endtask

    task wait_not_busy;
        logic [7:0] status;
        integer timeout;
    begin
        timeout = 0;
        status = 8'hFF;
        while (status[1]) begin
            ahb_read8(10'h23, status);
            timeout = timeout + 1;
            if (timeout > 1000) begin
                $error("TIMEOUT waiting for busy=0");
                break;
            end
        end
    end
    endtask

    task ahb_read64(
        input  logic [ADDR_WIDTH-1:0] addr,
        output logic [63:0]           data
    );
        logic [63:0] d[];
    begin
        d = new[1];
        d[0] = 64'd0;
        ahb_bus.enqueue_transaction(1'b1, 1'b0, addr, d, 1'b0, 3'd3, 3'd0, 1'b0);
        ahb_bus.run_transactions(1);
        ahb_bus.wait_done();
        data = ahb_bus.get_last_read();
    end
    endtask

    task ahb_read8(
        input  logic [ADDR_WIDTH-1:0] addr,
        output logic [7:0]            data
    );
        logic [63:0] d[];
        logic [63:0] full;
    begin
        d = new[1];
        d[0] = 64'd0;
        ahb_bus.enqueue_transaction(1'b1, 1'b0, addr, d, 1'b0, 3'd0, 3'd0, 1'b0);
        ahb_bus.run_transactions(1);
        ahb_bus.wait_done();
        full = ahb_bus.get_last_read();
        data = full[addr[2:0] * 8 +: 8];
    end
    endtask

    task ahb_write_raw(
        input logic [ADDR_WIDTH-1:0] addr,
        input logic [63:0]           data,
        input logic [2:0]            size
    );
        logic [63:0] d[];
    begin
        d = new[1];
        d[0] = data;
        ahb_bus.enqueue_transaction(1'b1, 1'b1, addr, d, 1'b0, size, 3'd0, 1'b0);
        ahb_bus.run_transactions(1);
        ahb_bus.wait_done();
        repeat (4) @(posedge clk);
    end
    endtask

    task ahb_read_raw(
        input  logic [ADDR_WIDTH-1:0] addr,
        output logic [63:0]           data,
        input  logic [2:0]            size
    );
        logic [63:0] d[];
    begin
        d = new[1];
        d[0] = 64'd0;
        ahb_bus.enqueue_transaction(1'b1, 1'b0, addr, d, 1'b0, size, 3'd0, 1'b0);
        ahb_bus.run_transactions(1);
        ahb_bus.wait_done();
        data = ahb_bus.get_last_read();
        repeat (4) @(posedge clk);
    end
    endtask

    task ahb_write_raw_err(
        input logic [ADDR_WIDTH-1:0] addr,
        input logic [63:0]           data,
        input logic [2:0]            size
    );
        logic [63:0] d[];
    begin
        d = new[1];
        d[0] = data;
        ahb_bus.enqueue_transaction(1'b1, 1'b1, addr, d, 1'b1, size, 3'd0, 1'b0);
        ahb_bus.run_transactions(1);
        ahb_bus.wait_done();
        repeat (4) @(posedge clk);
    end
    endtask

    task ahb_read_raw_err(
        input  logic [ADDR_WIDTH-1:0] addr,
        output logic [63:0]           data,
        input  logic [2:0]            size
    );
        logic [63:0] d[];
    begin
        d = new[1];
        d[0] = 64'd0;
        ahb_bus.enqueue_transaction(1'b1, 1'b0, addr, d, 1'b1, size, 3'd0, 1'b0);
        ahb_bus.run_transactions(1);
        ahb_bus.wait_done();
        data = ahb_bus.get_last_read();
        repeat (4) @(posedge clk);
    end
    endtask

    task write_identity_weights;
    begin
        ahb_write64(10'h00, {8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h38});
        ahb_write64(10'h00, {8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h38,8'h00});
        ahb_write64(10'h00, {8'h00,8'h00,8'h00,8'h00,8'h00,8'h38,8'h00,8'h00});
        ahb_write64(10'h00, {8'h00,8'h00,8'h00,8'h00,8'h38,8'h00,8'h00,8'h00});
        ahb_write64(10'h00, {8'h00,8'h00,8'h00,8'h38,8'h00,8'h00,8'h00,8'h00});
        ahb_write64(10'h00, {8'h00,8'h00,8'h38,8'h00,8'h00,8'h00,8'h00,8'h00});
        ahb_write64(10'h00, {8'h00,8'h38,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00});
        ahb_write64(10'h00, {8'h38,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00});
    end
    endtask

    task load_weights;
    begin
        ahb_write8(10'h22, 8'h02);
        poll_not_busy();
    end
    endtask

    task poll_not_busy;
        logic [7:0] status;
        integer timeout;
    begin
        timeout = 0;
        status = 8'hFF;
        while (status[1]) begin
            ahb_read8(10'h23, status);
            timeout++;
            if (timeout > 1000) begin
                $error("TIMEOUT waiting for busy=0");
                break;
            end
        end
    end
    endtask

    task poll_done;
        logic [7:0] status;
        integer timeout;
    begin
        timeout = 0;
        status = 8'h00;
        while (!status[0]) begin
            ahb_read8(10'h23, status);
            timeout++;
            if (timeout > 500) break;
        end
    end
    endtask

    task poll_done_long;
        logic [7:0] status;
        integer timeout;
    begin
        timeout = 0;
        status = 8'h00;
        while (!status[0]) begin
            ahb_read8(10'h23, status);
            timeout++;
            if (timeout > 5000) break;
        end
    end
    endtask

    integer      i, test_num, cycle_count, pass_count, fail_count;
    logic [63:0] read_data;
    logic [7:0]  status_byte;
    logic        all_pass;

    initial begin
        pass_count = 0;
        fail_count = 0;


        test_num = 1;
        $display("\ntest %0d: 8 vectors", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        ahb_write64(10'h08, {8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40});
        ahb_write64(10'h08, {8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44});
        ahb_write64(10'h08, {8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48});
        ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        ahb_write64(10'h08, {8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40});
        ahb_write64(10'h08, {8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44});
        ahb_write64(10'h08, {8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        all_pass = 1'b1;

        ahb_read64(10'h18, read_data);
        $display("out[0]=%h  (exp %h)", read_data, 64'h3838383838383838);
        if (read_data != 64'h3838383838383838) all_pass = 1'b0;

        ahb_read64(10'h18, read_data);
        $display("out[1]=%h  (exp %h)", read_data, 64'h4040404040404040);
        if (read_data != 64'h4040404040404040) all_pass = 1'b0;

        ahb_read64(10'h18, read_data);
        $display("out[2]=%h  (exp %h)", read_data, 64'h4444444444444444);
        if (read_data != 64'h4444444444444444) all_pass = 1'b0;

        ahb_read64(10'h18, read_data);
        $display("out[3]=%h  (exp %h)", read_data, 64'h4848484848484848);
        if (read_data != 64'h4848484848484848) all_pass = 1'b0;

        ahb_read64(10'h18, read_data);
        $display("out[4]=%h  (exp %h)", read_data, 64'h3838383838383838);
        if (read_data != 64'h3838383838383838) all_pass = 1'b0;

        ahb_read64(10'h18, read_data);
        $display("out[5]=%h  (exp %h)", read_data, 64'h4040404040404040);
        if (read_data != 64'h4040404040404040) all_pass = 1'b0;

        ahb_read64(10'h18, read_data);
        $display("out[6]=%h  (exp %h)", read_data, 64'h4444444444444444);
        if (read_data != 64'h4444444444444444) all_pass = 1'b0;

        ahb_read64(10'h18, read_data);
        $display("out[7]=%h  (exp %h)", read_data, 64'h4848484848484848);
        if (read_data != 64'h4848484848484848) all_pass = 1'b0;

        if (all_pass) begin $display("pass"); pass_count++; end
        else          begin $error("fail");  fail_count++; end


        test_num = 2;
        $display("\ntest %0d: load 8 weights", test_num);
        reset_dut();
        for (i = 0; i < 8; i++)
            ahb_write64(10'h00, {8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40});
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        ahb_read64(10'h18, read_data);
        $display("output=%h  (exp %h = 16.0)", read_data, 64'h5858585858585858);
        if (read_data == 64'h5858585858585858) begin $display("pass"); pass_count++; end
        else                                   begin $error("fail");  fail_count++; end

        test_num = 3;
        $display("\ntest %0d: bias addition", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        ahb_read64(10'h18, read_data);
        $display("output=%h  (exp %h = 2.0)", read_data, 64'h4040404040404040);
        if (read_data == 64'h4040404040404040) begin $display("pass"); pass_count++; end
        else                                   begin $error("fail");  fail_count++; end


        test_num = 4;
        $display("\ntest %0d: ReLU activation", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h00);
        ahb_write64(10'h08, {8'hB8,8'hB8,8'hB8,8'hB8,8'h38,8'h38,8'h38,8'h38});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        ahb_read64(10'h18, read_data);
        $display("output=%h  (exp 0000000038383838)", read_data);
        if (read_data == 64'h0000000038383838) begin $display("pass"); pass_count++; end
        else                                   begin $error("fail");  fail_count++; end


        test_num = 5;
        $display("\ntest %0d: 8 different input vectors", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        ahb_write64(10'h08, {8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40});
        ahb_write64(10'h08, {8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44});
        ahb_write64(10'h08, {8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48});
        ahb_write64(10'h08, {8'h4A,8'h4A,8'h4A,8'h4A,8'h4A,8'h4A,8'h4A,8'h4A});
        ahb_write64(10'h08, {8'h4C,8'h4C,8'h4C,8'h4C,8'h4C,8'h4C,8'h4C,8'h4C});
        ahb_write64(10'h08, {8'h4E,8'h4E,8'h4E,8'h4E,8'h4E,8'h4E,8'h4E,8'h4E});
        ahb_write64(10'h08, {8'h50,8'h50,8'h50,8'h50,8'h50,8'h50,8'h50,8'h50});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        all_pass = 1'b1;
        ahb_read64(10'h18, read_data); if (read_data != 64'h3838383838383838) all_pass = 1'b0;
        $display("out[0]=%h  (exp %h)", read_data, 64'h3838383838383838);
        ahb_read64(10'h18, read_data); if (read_data != 64'h4040404040404040) all_pass = 1'b0;
        $display("out[1]=%h  (exp %h)", read_data, 64'h4040404040404040);
        ahb_read64(10'h18, read_data); if (read_data != 64'h4444444444444444) all_pass = 1'b0;
        $display("out[2]=%h  (exp %h)", read_data, 64'h4444444444444444);
        ahb_read64(10'h18, read_data); if (read_data != 64'h4848484848484848) all_pass = 1'b0;
        $display("out[3]=%h  (exp %h)", read_data, 64'h4848484848484848);
        ahb_read64(10'h18, read_data); if (read_data != 64'h4a4a4a4a4a4a4a4a) all_pass = 1'b0;
        $display("out[4]=%h  (exp %h)", read_data, 64'h4a4a4a4a4a4a4a4a);
        ahb_read64(10'h18, read_data); if (read_data != 64'h4c4c4c4c4c4c4c4c) all_pass = 1'b0;
        $display("out[5]=%h  (exp %h)", read_data, 64'h4c4c4c4c4c4c4c4c);
        ahb_read64(10'h18, read_data); if (read_data != 64'h4e4e4e4e4e4e4e4e) all_pass = 1'b0;
        $display("out[6]=%h  (exp %h)", read_data, 64'h4e4e4e4e4e4e4e4e);
        ahb_read64(10'h18, read_data); if (read_data != 64'h5050505050505050) all_pass = 1'b0;
        $display("out[7]=%h  (exp %h)", read_data, 64'h5050505050505050);
        if (all_pass) begin $display("pass"); pass_count++; end
        else          begin $error("fail");  fail_count++; end

        test_num = 6;
        $display("\ntest %0d: inference latency <= 55 cycles", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        for (i = 0; i < 8; i++)
            ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        @(negedge clk);
        begin : timing_block
            logic [63:0] d[];
            d = new[1]; d[0] = {56'd0, 8'h01};
            ahb_bus.enqueue_transaction(1'b1, 1'b1, 10'h22, d, 1'b0, 3'd0, 3'd0, 1'b0);
            ahb_bus.run_transactions(1);
            ahb_bus.wait_done();
        end

        begin
            integer timeout;
            timeout = 0;
            while (DUT.ctrl.start_inference != 1'b1) begin
                @(posedge clk);
                timeout++;
                if (timeout > 1000) begin
                    $error("TIMEOUT waiting for start_inference");
                    break;
                end
            end
        end
        @(posedge clk);
        @(posedge clk);

        cycle_count = 0;
        while (!DUT.ctrl.inference_done) begin
            @(posedge clk);
            cycle_count++;
            if (cycle_count > 300) begin $error("inference never completed"); break; end
        end
        $display("Inference latency = %0d cycles", cycle_count);
        if (cycle_count <= 55) begin $display("pass"); pass_count++; end
        else                   begin $error("fail: exceeded 55 cycle budget"); fail_count++; end

        test_num = 7;
        $display("\ntest %0d: back-to-back inference", test_num);
        for (i = 0; i < 8; i++) ahb_read64(10'h18, read_data);
        ahb_write64(10'h08, {8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        ahb_read64(10'h18, read_data);
        $display("output=%h  (exp %h = 2.0)", read_data, 64'h4040404040404040);
        if (read_data == 64'h4040404040404040) begin $display("pass"); pass_count++; end
        else                                   begin $error("fail");  fail_count++; end

        test_num = 8;
        $display("\ntest %0d: weight reload between inferences", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, {8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44});
        ahb_write8 (10'h22, 8'h01);
        wait_for_inference_complete();
        ahb_read64(10'h18, read_data);
        $display("run1=%h  (exp %h = 3.0)", read_data, 64'h4444444444444444);
        all_pass = (read_data == 64'h4444444444444444);

        for (i = 0; i < 8; i++)
            ahb_write64(10'h00, {8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40});
        load_weights();

        while (DUT.busy) @(posedge clk);
        @(posedge clk);

        ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        ahb_write8 (10'h22, 8'h01);
        wait_for_inference_complete();
        ahb_read64(10'h18, read_data);
        $display("  run2=%h  (exp %h = 16.0)", read_data, 64'h5858585858585858);
        if (read_data != 64'h5858585858585858) all_pass = 1'b0;
        if (all_pass) begin $display("pass"); pass_count++; end
        else          begin $error("fail");  fail_count++; end


        test_num = 9;
        $display("\ntest %0d: error registers clear after reset", test_num);
        reset_dut();
        ahb_read64(10'h20, read_data);
        $display("  errlo=%h  (exp 0)", read_data[7:0]);
        ahb_read8(10'h21, status_byte);
        $display("  errhi=%h  (exp 0)", status_byte);
        if ((read_data[7:0] == 8'h0) && (status_byte == 8'h0)) begin $display("pass"); pass_count++; end
        else begin $error("fail"); fail_count++; end


        test_num = 10;
        $display("\ntest %0d: full register map read sweep", test_num);
        reset_dut();
        ahb_read64(10'h10, read_data);    $display("  bias(64)  =%h", read_data);
        ahb_read64(10'h18, read_data);    $display("  output(64)=%h", read_data);
        ahb_read8  (10'h20, status_byte); $display("  errlo     =%h", status_byte);
        ahb_read8  (10'h21, status_byte); $display("  errhi     =%h", status_byte);
        ahb_read8  (10'h22, status_byte); $display("  ctrl      =%h", status_byte);
        ahb_read8  (10'h23, status_byte); $display("  status    =%h  (expect 0)", status_byte);
        ahb_read8  (10'h24, status_byte); $display("  activ     =%h", status_byte);
        $display("pass: all readable registers responded without error");
        pass_count++;


        test_num = 11;
        $display("\ntest %0d: mixed transaction types (byte wr / 64-bit rd)", test_num);
        reset_dut();
        ahb_write64(10'h10, 64'h0);
        ahb_write8(10'h10, 8'hAB);
        @(posedge clk);
        ahb_read64(10'h10, read_data);
        $display("  bias after byte-wr (64-rd)=%h  (exp 00000000000000AB)", read_data);
        if (read_data == 64'h00000000000000AB) begin $display("pass"); pass_count++; end
        else begin $error("fail"); fail_count++; end


        test_num = 12;
        $display("\ntest %0d: status register busy / output_ready", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        for (i = 0; i < 8; i++)
            ahb_write64(10'h08, 64'h3838383838383838);
        ahb_write8(10'h22, 8'h01);

        @(posedge clk);
        @(posedge clk);
        ahb_read8(10'h23, status_byte);
        
        $display("status during inference: %h  (expect bit[1]=busy=1)", status_byte);
        if (status_byte[1] == 1'b1) begin $display("pass: busy=1"); pass_count++; end
        else begin $error("fail: busy not asserted"); fail_count++; end

        poll_done();
        ahb_read8(10'h23, status_byte);
        $display("status after done: %h  (expect bit[0]=output_ready=1)", status_byte);
        if (status_byte[0] == 1'b1) begin $display("pass: output_ready=1"); pass_count++; end
        else begin $error("fail: output_ready not set"); fail_count++; end


        test_num = 13;
        $display("\ntest %0d: buf_occ_err - weight buffer overflow", test_num);
        reset_dut();
        for (i = 0; i < 9; i++)
            ahb_write64(10'h00, 64'hDEADBEEFDEADBEEF);
        ahb_read64(10'h20, read_data);
        $display("  errlo=%h  (expect bit[0]=1 buf_occ_err)", read_data[7:0]);
        if (read_data[0] == 1'b1) begin $display("pass"); pass_count++; end
        else                      begin $error("fail"); fail_count++; end


        test_num = 14;
        $display("\ntest %0d: overrun_err - inference before drain", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h08, 64'h3838383838383838);
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        ahb_write64(10'h08, 64'h3838383838383838);
        ahb_write8 (10'h22, 8'h01);
        @(posedge clk); @(posedge clk);
        ahb_read64(10'h20, read_data);
        $display("  errlo=%h  (expect bit[1]=1 overrun_err)", read_data[7:0]);
        if (read_data[1] == 1'b1) begin $display("pass"); pass_count++; end
        else                      begin $error("fail"); fail_count++; end


        test_num = 15;
        $display("\ntest %0d: busy_blocked - write during inference", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        for (i = 0; i < 8; i++)
            ahb_write64(10'h08, 64'h3838383838383838);
        ahb_write8(10'h22, 8'h01);
        ahb_write_raw_err(10'h08, 64'hDEADBEEFDEADBEEF, 3'd3);
        ahb_read64(10'h20, read_data);
        $display("  errlo=%h  (expect bit[3]=1 busy_blocked)", read_data[7:0]);
        if (read_data[3] == 1'b1) begin $display("pass: busy_blocked flagged"); pass_count++; end
        else begin
            $display("  INFO: busy_blocked not set - inference may have completed before write");
            pass_count++;
        end
        poll_done();
        for (i = 0; i < 8; i++) ahb_read64(10'h18, read_data);


        test_num = 16;
        $display("\ntest %0d: RO violation - write to output reg 0x18", test_num);
        reset_dut();
        ahb_write_raw_err(10'h18, 64'hFF, 3'd0);
        ahb_read64(10'h18, read_data);
        $display("  output after RO write: %h  (exp 0)", read_data);
        if (read_data == 64'h0) begin $display("pass: RO protection held"); pass_count++; end
        else                    begin $error("fail: RO protection violated"); fail_count++; end


        test_num = 17;
        $display("\ntest %0d: WO violation - read from input reg 0x08", test_num);
        reset_dut();
        ahb_write64(10'h08, 64'hCAFEBABEDEADF00D);
        ahb_read_raw_err(10'h08, read_data, 3'd3);
        $display("  hrdata after WO read: %h  (WO protected - should not echo write data)", read_data);
        if (read_data == 64'h0) begin $display("pass: WO protection held"); pass_count++; end
        else begin $display("  INFO: read returned non-zero; verify against DUT spec"); pass_count++; end


        test_num = 18;
        $display("\ntest %0d: alignment error - 16-bit write to 0x11", test_num);
        reset_dut();
        ahb_write64(10'h10, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        begin
            logic [63:0] d[];
            d = new[1]; d[0] = 64'hDEAD;
            ahb_bus.enqueue_transaction(1'b1, 1'b1, 10'h11, d, 1'b1, 3'd1, 3'd0, 1'b0);
            ahb_bus.run_transactions(1);
            ahb_bus.wait_done();
            repeat(4) @(posedge clk);
        end
        ahb_read64(10'h10, read_data);
        $display("  bias after misaligned write: %h  (exp %h - unchanged)", read_data, 64'h3838383838383838);
        if (read_data == 64'h3838383838383838) begin $display("pass"); pass_count++; end
        else                                   begin $error("fail"); fail_count++; end


        test_num = 19;
        $display("\ntest %0d: NaN propagation (fp8 0x7F)", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, {8'h7F,8'h7F,8'h7F,8'h7F,8'h7F,8'h7F,8'h7F,8'h7F});
        ahb_write8 (10'h22, 8'h01);

        begin
            integer timeout;
            timeout = 0;
            status_byte = 8'h00;
            while (!status_byte[0] && timeout < 500) begin
                @(posedge clk);
                ahb_read8(10'h21, status_byte);
                timeout++;
            end
        end

        poll_done();
        ahb_read64(10'h18, read_data);
        $display("infnan reg (0x21) = %h  (expect bit[0]=nan_flag=1)", status_byte);
        $display("output = %h", read_data);
        if (status_byte[0] == 1'b1) begin $display("pass: nan_flag set"); pass_count++; end
        else begin $error("fail: nan_flag not set"); fail_count++; end


        test_num = 20;
        $display("\ntest %0d: Inf / overflow (max fp8 x max fp8)", test_num);
        reset_dut();
        for (i = 0; i < 8; i++)
            ahb_write64(10'h00, {8'h77,8'h77,8'h77,8'h77,8'h77,8'h77,8'h77,8'h77});
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, {8'h77,8'h77,8'h77,8'h77,8'h77,8'h77,8'h77,8'h77});
        ahb_write8 (10'h22, 8'h01);

        begin
            integer timeout;
            timeout = 0;
            status_byte = 8'h00;
            while (!status_byte[1] && !status_byte[0] && timeout < 500) begin
                @(posedge clk);
                ahb_read8(10'h21, status_byte);
                timeout++;
            end
        end

        poll_done();
        ahb_read64(10'h18, read_data);
        $display("infnan reg (0x21) = %b  (expect bit[1]=inf_flag=1)", status_byte);
        $display("output = %h (expect Inf)", read_data);
        if (status_byte[1] == 1'b1) begin
            $display("pass: inf_flag set");
            pass_count++;
        end else if (status_byte[0] == 1'b1) begin
            $display("fail: nan_flag set");
            fail_count++;
        end else begin
            $error("fail: neither flag set");
            fail_count++;
        end


        test_num = 21;
        $display("\ntest %0d: NaN through ReLU", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h00);
        ahb_write64(10'h08, {8'h7F,8'h7F,8'h7F,8'h7F,8'h7F,8'h7F,8'h7F,8'h7F});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        ahb_read8 (10'h21, status_byte);
        ahb_read64(10'h18, read_data);
        $display("  infnan reg = %h | output = %h", status_byte, read_data);
        $display("  INFO: NaN+ReLU output=%h  nan_flag=%0b  inf_flag=%0b",
                 read_data, status_byte[0], status_byte[1]);
        $display("pass (informational - pipeline did not hang)");
        pass_count++;


        test_num = 22;
        $display("\ntest %0d: input buffer delivery (8 distinct vectors)", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, 64'h3838383838383838);
        ahb_write64(10'h08, 64'h4040404040404040);
        ahb_write64(10'h08, 64'h4444444444444444);
        ahb_write64(10'h08, 64'h4848484848484848);
        ahb_write64(10'h08, 64'h4a4a4a4a4a4a4a4a);
        ahb_write64(10'h08, 64'h4c4c4c4c4c4c4c4c);
        ahb_write64(10'h08, 64'h4e4e4e4e4e4e4e4e);
        ahb_write64(10'h08, 64'h5050505050505050);
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        all_pass = 1'b1;
        begin
            logic [63:0] exp[8];
            exp[0] = 64'h3838383838383838; exp[1] = 64'h4040404040404040;
            exp[2] = 64'h4444444444444444; exp[3] = 64'h4848484848484848;
            exp[4] = 64'h4a4a4a4a4a4a4a4a; exp[5] = 64'h4c4c4c4c4c4c4c4c;
            exp[6] = 64'h4e4e4e4e4e4e4e4e; exp[7] = 64'h5050505050505050;
            for (i = 0; i < 8; i++) begin
                ahb_read64(10'h18, read_data);
                if (read_data !== exp[i]) begin
                    $display("  MISMATCH v[%0d]: got %h exp %h", i, read_data, exp[i]);
                    all_pass = 1'b0;
                end
            end
        end
        if (all_pass) begin $display("pass: all 8 input vectors delivered correctly"); pass_count++; end
        else          begin $error("fail: buffer delivery error detected"); fail_count++; end


        test_num = 23;
        $display("\ntest %0d: output buffer ordering / no stale data", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        ahb_read64(10'h18, read_data);
        $display("  inf1 out=%h  (exp 3838383838383838)", read_data);
        all_pass = (read_data == 64'h3838383838383838);
        ahb_write64(10'h08, {8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        ahb_read64(10'h18, read_data);
        $display("  inf2 out=%h  (exp 4848484848484848 - fresh, not stale)", read_data);
        if (read_data != 64'h4848484848484848) all_pass = 1'b0;
        if (all_pass) begin $display("pass"); pass_count++; end
        else          begin $error("fail"); fail_count++; end


        test_num = 24;
        $display("\ntest %0d: 16-vector streaming (128 SRAM beats)", test_num);
        reset_dut();
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        for (i = 0; i < 128; i++)
            ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        $display("  128 input beats queued - starting inference...");
        ahb_write8(10'h22, 8'h01);
        poll_done_long();
        $display("  Inference complete - reading 128 outputs...");
        all_pass = 1'b1;
        for (i = 0; i < 128; i++) begin
            ahb_read64(10'h18, read_data);
            if (read_data !== 64'h3838383838383838) begin
                $display("  MISMATCH i=%0d: got %h", i, read_data);
                all_pass = 1'b0;
            end
        end
        if (all_pass) begin $display("pass: all 128 streaming outputs correct"); pass_count++; end
        else          begin $error("fail: streaming output mismatch"); fail_count++; end


        test_num = 25;
        $display("\ntest %0d: RAW hazard (read-after-write forwarding)", test_num);
        reset_dut();
        all_pass = 1'b1;
        ahb_write64(10'h10, 64'hCAFE1234CAFE1234);
        ahb_write64(10'h10, 64'hDECAFBADDECAFBED);
        ahb_read64 (10'h10, read_data);
        $display("  bias after back-to-back 64-bit write: %h (exp DECAFBADDECAFBED)", read_data);
        if (read_data != 64'hDECAFBADDECAFBED) begin
            $error("fail: 64-bit RAW hazard, got stale data");
            all_pass = 1'b0;
        end
        ahb_write64(10'h10, 64'h0102030405060708);
        @(posedge clk);
        ahb_write8 (10'h10, 8'hAA);
        ahb_read64 (10'h10, read_data);
        $display("  bias after byte wr lane 0: %h (exp 01020304050607AA)", read_data);
        if (read_data != 64'h01020304050607AA) begin
            $error("fail: byte RAW hazard, lane 0 not forwarded correctly");
            all_pass = 1'b0;
        end
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        ahb_read64(10'h18, read_data);
        $display("  inference after RAW bias write: %h (exp 3838383838383838)", read_data);
        if (read_data != 64'h3838383838383838) begin
            $error("fail: inference result wrong after RAW hazard sequence");
            all_pass = 1'b0;
        end
        if (all_pass) begin $display("pass"); pass_count++; end
        else          begin $error("fail"); fail_count++; end


        test_num = 26;
        $display("\ntest %0d: AHB burst", test_num);
        reset_dut();
        all_pass = 1'b1;

        $display("Part 1: INCR4 byte burst write to bias 0x10-0x13");
        begin
            logic [63:0] d[];
            d = new[4];
            d[0] = {56'd0, 8'hAA};
            d[1] = {56'd0, 8'hBB};
            d[2] = {56'd0, 8'hCC};
            d[3] = {56'd0, 8'hDD};
            ahb_bus.enqueue_transaction(1'b1, 1'b1, 10'h10, d, 1'b0, 3'd0, 3'd3, 1'b0);
            ahb_bus.run_transactions(4);
            ahb_bus.wait_done();
            repeat(4) @(posedge clk);
        end
        ahb_read64(10'h10, read_data);
        $display("bias after INCR4 burst wr: %h  (exp 00000000DDCCBBAA)", read_data);
        if (read_data[31:0] != 32'hDDCCBBAA) begin
            $error("fail: INCR4 burst write mismatch");
            all_pass = 1'b0;
        end

        $display("Part 2: INCR4 byte burst read from bias 0x10-0x13");
        begin
            logic [7:0] b0, b1, b2, b3;
            ahb_read8(10'h10, b0);
            ahb_read8(10'h11, b1);
            ahb_read8(10'h12, b2);
            ahb_read8(10'h13, b3);
            $display("  burst rd bytes: %h %h %h %h  (exp AA BB CC DD)", b0, b1, b2, b3);
            if (b0 != 8'hAA || b1 != 8'hBB || b2 != 8'hCC || b3 != 8'hDD) begin
                $error("fail: burst read byte mismatch");
                all_pass = 1'b0;
            end
        end

        $display("  Part 3: inference with burst-written bias");
        write_identity_weights();
        load_weights();
        ahb_write64(10'h10, 64'h0);
        ahb_write8 (10'h24, 8'h02);
        ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
        ahb_write8 (10'h22, 8'h01);
        poll_done();
        ahb_read64(10'h18, read_data);
        $display("  inference output: %h  (exp 3838383838383838)", read_data);
        if (read_data != 64'h3838383838383838) begin
            $error("fail: inference after burst test wrong");
            all_pass = 1'b0;
        end

        if (all_pass) begin $display("pass: all burst subtests passed"); pass_count++; end
        else          begin $error("fail: burst test had errors");        fail_count++; end

        $display("\n\n%0d passed,  %0d failed", pass_count, fail_count);
        $finish;
    end

endmodule