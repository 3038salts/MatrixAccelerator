`timescale 1ns / 10ps
/* verilator coverage_off */

module tb_conversion ();

    localparam CLK_PERIOD = 10ns;
    logic [7:0] eight;
    logic [15:0] sixteen;
    conversion DUT (.*);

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
        eight = 8'b0;
        @(posedge clk);
        @(posedge clk);
        @(negedge clk);
        n_rst = 1;
        @(posedge clk);
        @(posedge clk);
    end
    endtask

    task check_output;
		input logic [15:0] expected_sixteen;
		input string tag;
		begin
			if (sixteen != expected_sixteen)
				$display("Test case failed for %s. Exp: %h Got: %h", tag, expected_sixteen, sixteen);
		end
	endtask

    typedef struct {
		logic [7:0] eight;
        logic [15:0] sixteen;
		string tag;
	} testVector_t;

	testVector_t test_vec[40];

    task set_tv;
		input logic [7:0] tv_eight;
        input logic [15:0] tv_sixteen;
		input integer idx;
		input string tv_tag;
	begin
		test_vec[idx].eight = tv_eight;
		test_vec[idx].sixteen = tv_sixteen;
		test_vec[idx].tag = tv_tag;
	end
	endtask

    integer i, j;
    localparam NaN_8 = 8'h79;
    localparam posinf_8 = 8'h78;
    localparam neginf_8 = 8'hf8;
	localparam NaN_16 = 16'h7C80;
	localparam posinf_16 = 16'h7C00;
	localparam neginf_16 = 16'hFC00;

    initial begin
        n_rst = 1;
        reset_dut;
        i = 0;
        j = 0;
        @(negedge clk);
        check_output(16'b0, "reset");

        set_tv(NaN_8, NaN_16, i++, "NaN");
        set_tv(posinf_8, posinf_16, i++, "+inf");
        set_tv(neginf_8, neginf_16, i++, "-inf");
        set_tv(8'h0, 16'h0, i++, "0");
        set_tv(8'h23, 16'h3180, i++, "0.171875");
        set_tv(8'h66, 16'h5300, i++, "56");
        set_tv(8'h43, 16'h4180, i++, "2.75");

		for (j = 0; j < i; j++) begin
			eight = test_vec[j].eight;
			@(negedge clk);
			check_output(test_vec[j].sixteen, test_vec[j].tag);
		end

        $finish;
    end
endmodule

/* verilator coverage_on */

