`timescale 1ns / 10ps
/* verilator coverage_off */

module tb_skew_buf ();

	localparam CLK_PERIOD = 10ns;

	logic clk, n_rst, load_weights;
	logic [63:0] inputs, stag_inputs;

	skew_buf DUT (.*);

	initial begin
		$dumpfile("waveform.vcd");
		$dumpvars;
	end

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
		load_weights = 0;
		inputs = 64'b0;
		@(posedge clk);
		@(posedge clk);
		@(negedge clk);
		n_rst = 1;
		@(posedge clk);
		@(posedge clk);
	end
	endtask

	task check_output;
		input logic [63:0] expected_stag_inputs;
		input string tag;
		begin
			if (stag_inputs != expected_stag_inputs)
				$display("Test case failed for %s. Exp: %h Got: %h", tag, expected_stag_inputs, stag_inputs);
		end
	endtask

	typedef struct {
		logic load_weights;
		logic [63:0] inputs, stag_inputs;
		string tag;
	} testVector_t;

	testVector_t test_vec[16];

	task set_tv;
		input logic tv_load_weights;
		input logic [63:0] tv_inputs, tv_stag_inputs;
		input integer idx;
		input string tv_tag;
	begin
		test_vec[idx].load_weights = tv_load_weights;
		test_vec[idx].inputs = tv_inputs;
		test_vec[idx].stag_inputs = tv_stag_inputs;
		test_vec[idx].tag = tv_tag;
	end
	endtask

	integer i, j;

	initial begin
		// weights, need row 1 at LSB because of skew buffer
		automatic logic [63:0] weights_col1_vector = 64'h3c_3c_3c_3c_3c_3c_3c_3c; // 1.5
		automatic logic [63:0] weights_col2_vector = 64'h40_40_40_40_40_40_40_40; // 2
		automatic logic [63:0] weights_col3_vector = 64'h44_44_44_44_44_44_44_44; // 3
		automatic logic [63:0] weights_col4_vector = 64'h38_38_38_38_38_38_38_38; // 1 for all following
		automatic logic [63:0] weights_col5_vector = 64'h38_38_38_38_38_38_38_38;
		automatic logic [63:0] weights_col6_vector = 64'h38_38_38_38_38_38_38_38;
		automatic logic [63:0] weights_col7_vector = 64'h38_38_38_38_38_38_38_38;
		automatic logic [63:0] weights_col8_vector = 64'h38_38_38_38_38_38_38_40; // 1st row, last col is a 2!!!

		// inputs, need row 1 at LSB because of skew buffer, transposed
		automatic logic [63:0] inputs_col1_vector = 64'h50_4e_4c_4a_48_44_40_38;
		automatic logic [63:0] inputs_col2_vector = 64'h50_4e_4c_4a_48_44_40_38;
		automatic logic [63:0] inputs_col3_vector = 64'h50_4e_4c_4a_48_44_40_38;
		automatic logic [63:0] inputs_col4_vector = 64'h50_4e_4c_4a_48_44_40_38;
		automatic logic [63:0] inputs_col5_vector = 64'h50_4e_4c_4a_48_44_40_38;
		automatic logic [63:0] inputs_col6_vector = 64'h50_4e_4c_4a_48_44_40_38;
		automatic logic [63:0] inputs_col7_vector = 64'h50_4e_4c_4a_48_44_40_38;
		automatic logic [63:0] inputs_col8_vector = 64'h50_4e_4c_4a_48_44_40_38;

		// stag_inputs, need row 1 at LSB because of skew buffer, transposed
		automatic logic [63:0] stag_inputs_col1_vector = 64'h00_00_00_00_00_00_00_38;
		automatic logic [63:0] stag_inputs_col2_vector = 64'h00_00_00_00_00_00_40_38;
		automatic logic [63:0] stag_inputs_col3_vector = 64'h00_00_00_00_00_44_40_38;
		automatic logic [63:0] stag_inputs_col4_vector = 64'h00_00_00_00_48_44_40_38;
		automatic logic [63:0] stag_inputs_col5_vector = 64'h00_00_00_4a_48_44_40_38;
		automatic logic [63:0] stag_inputs_col6_vector = 64'h00_00_4c_4a_48_44_40_38;
		automatic logic [63:0] stag_inputs_col7_vector = 64'h00_4e_4c_4a_48_44_40_38;
		automatic logic [63:0] stag_inputs_col8_vector = 64'h50_4e_4c_4a_48_44_40_38;
		automatic logic [63:0] stag_inputs_col9_vector = 64'h50_4e_4c_4a_48_44_40_00;
		automatic logic [63:0] stag_inputs_col10_vector = 64'h50_4e_4c_4a_48_44_00_00;
		automatic logic [63:0] stag_inputs_col11_vector = 64'h50_4e_4c_4a_48_00_00_00;
		automatic logic [63:0] stag_inputs_col12_vector = 64'h50_4e_4c_4a_00_00_00_00;
		automatic logic [63:0] stag_inputs_col13_vector = 64'h50_4e_4c_00_00_00_00_00;
		automatic logic [63:0] stag_inputs_col14_vector = 64'h50_4e_00_00_00_00_00_00;
		automatic logic [63:0] stag_inputs_col15_vector = 64'h50_00_00_00_00_00_00_00;
		automatic logic [63:0] stag_inputs_col16_vector = 64'h00_00_00_00_00_00_00_00;

		n_rst = 1;
		reset_dut;
		i = 0;
		j = 0;

		check_output(64'h0, "reset");
		@(negedge clk);

		// setting weights
		set_tv(1'b1, weights_col8_vector, weights_col8_vector, i++, "load weights col 8");
		set_tv(1'b1, weights_col7_vector, weights_col7_vector, i++, "load weights col 7");
		set_tv(1'b1, weights_col6_vector, weights_col6_vector, i++, "load weights col 6");
		set_tv(1'b1, weights_col5_vector, weights_col5_vector, i++, "load weights col 5");
		set_tv(1'b1, weights_col4_vector, weights_col4_vector, i++, "load weights col 4");
		set_tv(1'b1, weights_col3_vector, weights_col3_vector, i++, "load weights col 3");
		set_tv(1'b1, weights_col2_vector, weights_col2_vector, i++, "load weights col 2");
		set_tv(1'b1, weights_col1_vector, weights_col1_vector, i++, "load weights col 1");

		// load inputs
		set_tv(1'b0, inputs_col8_vector, stag_inputs_col1_vector, i++, "loading 8th col staggered inputs");
		set_tv(1'b0, inputs_col7_vector, stag_inputs_col2_vector, i++, "loading 7th col staggered inputs");
		set_tv(1'b0, inputs_col6_vector, stag_inputs_col3_vector, i++, "loading 6th col staggered inputs");
		set_tv(1'b0, inputs_col5_vector, stag_inputs_col4_vector, i++, "loading 5th col staggered inputs");
		set_tv(1'b0, inputs_col4_vector, stag_inputs_col5_vector, i++, "loading 4th col staggered inputs");
		set_tv(1'b0, inputs_col3_vector, stag_inputs_col6_vector, i++, "loading 3rd col staggered inputs");
		set_tv(1'b0, inputs_col2_vector, stag_inputs_col7_vector, i++, "loading 2nd col staggered inputs");
		set_tv(1'b0, inputs_col1_vector, stag_inputs_col8_vector, i++, "loading 1st col staggered inputs");

		// reset inputs
		set_tv(1'b0, 64'b0, stag_inputs_col9_vector, i++, "reset 1");
		set_tv(1'b0, 64'b0, stag_inputs_col10_vector, i++, "reset 2");
		set_tv(1'b0, 64'b0, stag_inputs_col11_vector, i++, "reset 3");
		set_tv(1'b0, 64'b0, stag_inputs_col12_vector, i++, "reset 4");
		set_tv(1'b0, 64'b0, stag_inputs_col13_vector, i++, "reset 5");
		set_tv(1'b0, 64'b0, stag_inputs_col14_vector, i++, "reset 6");
		set_tv(1'b0, 64'b0, stag_inputs_col15_vector, i++, "reset 7");
		set_tv(1'b0, 64'b0, stag_inputs_col16_vector, i++, "reset 8");

		for (j = 0; j < i; j++) begin
			load_weights = test_vec[j].load_weights;
			inputs = test_vec[j].inputs;
			if (j == 8) begin
				@(posedge clk);
				check_output(test_vec[j].stag_inputs, test_vec[j].tag);
			end
			else begin
				@(negedge clk);
				check_output(test_vec[j].stag_inputs, test_vec[j].tag);
			end
		end
		$finish;
	end
endmodule

/* verilator coverage_on */

