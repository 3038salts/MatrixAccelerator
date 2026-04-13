`timescale 1ns / 10ps
/* verilator coverage_off */

module tb_systolic ();

	localparam CLK_PERIOD = 10ns;

	logic clk, n_rst, load_weights;
	logic [63:0] inputs, bias, corrected_activations;
	logic [2:0] activation_mode;
	logic [1:0] infnan;
	systolic DUT (.*);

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
		bias = 64'b0;
		activation_mode = 3'b0;
		@(posedge clk);
		@(posedge clk);
		@(negedge clk);
		n_rst = 1;
		@(posedge clk);
		@(posedge clk);
	end
	endtask

	task check_output;
		input logic [63:0] expected_corrected_activations;
		input logic [1:0] expected_infnan;
		input string tag;
		begin
			if (corrected_activations != expected_corrected_activations ||
				infnan != expected_infnan)
				$display("Test case failed for %s. Exp: %h, %h Got: %h, %h", tag, expected_corrected_activations, expected_infnan, corrected_activations, infnan);
		end
	endtask

	typedef struct {
		logic load_weights;
		logic [63:0] inputs, bias, corrected_activations;
		logic [2:0] activation_mode;
		logic [1:0] infnan;
		string tag;
	} testVector_t;

	testVector_t test_vec[100];

	task set_tv;
		input logic tv_load_weights;
		input logic [63:0] tv_inputs, tv_bias, tv_corrected_activations;
		input logic [2:0] tv_activation_mode;
		input logic [1:0] tv_infnan;
		input integer idx;
		input string tv_tag;
	begin
		test_vec[idx].load_weights = tv_load_weights;
		test_vec[idx].inputs = tv_inputs;
		test_vec[idx].bias = tv_bias;
		test_vec[idx].corrected_activations = tv_corrected_activations;
		test_vec[idx].activation_mode = tv_activation_mode;
		test_vec[idx].infnan = tv_infnan;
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

		// bias, all 1s
		// automatic logic [63:0] bias_vector = 64'h38_38_38_38_38_38_38_38;
		automatic logic [63:0] bias_vector = 64'h0;

		// expected answer after everything
		automatic logic [63:0] answer_vector = 64'hff_ff_ff_ff_ff_ff_ff_ff;

		n_rst = 1;
		reset_dut;
		i = 0;
		j = 0;

		// load weights
		set_tv(1'b1, weights_col8_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 8th col weights");
		set_tv(1'b1, weights_col7_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 7th col weights");
		set_tv(1'b1, weights_col6_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 6th col weights");
		set_tv(1'b1, weights_col5_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 5th col weights");
		set_tv(1'b1, weights_col4_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 4th col weights");
		set_tv(1'b1, weights_col3_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 3rd col weights");
		set_tv(1'b1, weights_col2_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 2nd col weights");
		set_tv(1'b1, weights_col1_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 1st col weights");

		// load inputs
		set_tv(1'b0, inputs_col8_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 8th col staggered inputs");
		set_tv(1'b0, inputs_col7_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 7th col staggered inputs");
		set_tv(1'b0, inputs_col6_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 6th col staggered inputs");
		set_tv(1'b0, inputs_col5_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 5th col staggered inputs");
		set_tv(1'b0, inputs_col4_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 4th col staggered inputs");
		set_tv(1'b0, inputs_col3_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 3rd col staggered inputs");
		set_tv(1'b0, inputs_col2_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 2nd col staggered inputs");
		set_tv(1'b0, inputs_col1_vector, bias_vector, answer_vector, 3'b0, 2'b0, i++, "loading 1st col staggered inputs");

		for (j = 0; j < i; j++) begin
			load_weights = test_vec[j].load_weights;
			inputs = test_vec[j].inputs;
			bias = test_vec[j].bias;
			activation_mode = test_vec[j].activation_mode;
			if (j != 0) begin
				check_output(test_vec[j - 1].corrected_activations, test_vec[j - 1].infnan, test_vec[j - 1].tag);
			end
			@(negedge clk);
		end

		for (j = 0; j < 30; j++) begin
			check_output(test_vec[j].corrected_activations, test_vec[j].infnan, "cycles");
			@(negedge clk);
		end
		

		$finish;
	end
endmodule

/* verilator coverage_on */

