`timescale 1ns / 10ps
/* verilator coverage_off */

module tb_ahb_accelerator ();

    localparam CLK_PERIOD = 10ns;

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

    ahb_accelerator DUT (
        .clk(clk), .n_rst(n_rst), .hsel(hsel), .haddr(haddr), .htrans(htrans), .hburst(hburst), .hsize(hsize), .hwrite(hwrite), .hwdata(hwdata), .hrdata(hrdata), .hresp(hresp), .hready(hready)
    );

    ahb_model_updated #(.DATA_WIDTH(8), .ADDR_WIDTH(10)) BFM (
        .clk(clk), .hsel(hsel). haddr(haddr), .hsize(hsize), .htrans(htrans), .hburst(hburst), .hwrite(hwrite), .hwdata(hwdata), .hrdata(hrdata), .hresp(hresp), .hready(hready)
    );

    initial begin
        n_rst = 1;

        reset_dut;

        $finish;
    end
endmodule

/* verilator coverage_on */

