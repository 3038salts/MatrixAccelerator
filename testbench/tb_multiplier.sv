`timescale 1ns / 10ps
/* verilator coverage_off */

module tb_multiplier ();

	localparam CLK_PERIOD = 10ns;

	logic [15:0] data, weights, preresult;
	multiplier DUT (.*);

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
		data = 16'b0;
		weights = 16'b0;
		@(posedge clk);
		@(posedge clk);
		@(negedge clk);
		n_rst = 1;
		@(posedge clk);
		@(posedge clk);
	end
	endtask

	task check_output;
		input logic [15:0] expected_preresult;
		input string tag;
		begin
			if (preresult != expected_preresult) 
				$display("Test case failed for %s. Exp: %h Got: %h", tag, expected_preresult, preresult);
		end
	endtask

	typedef struct {
		logic [15:0] data;
		logic [15:0] weights;
		logic [15:0] preresult;
		string tag;
	} testVector_t;

	testVector_t test_vec[20];

	task set_tv;
		input logic [15:0] tv_data, tv_weights, tv_preresult;
		input integer idx;
		input string tv_tag;
	begin
		test_vec[idx].data = tv_data;
		test_vec[idx].weights = tv_weights;
		test_vec[idx].preresult = tv_preresult;
		test_vec[idx].tag = tv_tag;
	end
	endtask

	integer i, j;
	localparam NaN = 16'h7C01;
	localparam posinf = 16'h7C00;
	localparam neginf = 16'hFC00;

	initial begin
		n_rst = 1;
		reset_dut;
		i = 0;
		j = 0;
		@(negedge clk);
		check_output(16'b0, "reset");

		// NaN multiplication
		set_tv(NaN, NaN, NaN, i++, "NaN * NaN");
		set_tv(NaN, 16'h4206, NaN, i++, "NaN * 3.012");
		set_tv(NaN, posinf, NaN, i++, "NaN * Inf");
		set_tv(NaN, 16'h0000, NaN, i++, "NaN * 0");
		set_tv(posinf, 16'h0000, NaN, i++, "+Inf * Zero");
		set_tv(neginf, 16'h0000, NaN, i++, "-Inf * Zero");

		// Inf Multiplication
		set_tv(posinf, posinf, posinf, i++, "+Inf * +Inf");
		set_tv(neginf, posinf, neginf, i++, "-Inf * +Inf");
		set_tv(posinf, 16'hBF80, neginf, i++, "Inf * -1.875");
		set_tv(16'h6580, 16'h5640, posinf, i++, "1408 * 100");

		// Zero Multiplication
        set_tv(16'h0000, 16'h0000, 16'h0000, i++, "0 * 0");
        set_tv(16'h8000, 16'h0000, 16'h8000, i++, "-0 * 0");
        set_tv(16'h0000, 16'h3C00, 16'h0000, i++, "0 * 1");
        set_tv(16'h8000, 16'h4000, 16'h8000, i++, "-0 * 2");

        // Normal Multiplication
        set_tv(16'h56e6, 16'h3953, 16'h5497, i++, "110.4 * 0.6655");
        set_tv(16'h2CCA, 16'hCB57, 16'hBC65, i++, "0.0748 * -14.68"); 
        set_tv(16'h48A7, 16'h423E, 16'h4F43, i++, "9.305 * 3.121");
		set_tv(16'h3E00, 16'h3F01, 16'h4141, i++, "1.5 * 1.751"); // rounding up

		for (j = 0; j < i; j++) begin
			data = test_vec[j].data;
			weights = test_vec[j].weights;
			@(negedge clk);
			check_output(test_vec[j].preresult, test_vec[j].tag);
		end

		$finish;
	end
endmodule

/* verilator coverage_on */

