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
		input logic valid;
		input string tag;
		begin
			if (valid & (corrected_activations != expected_corrected_activations |
				infnan != expected_infnan))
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

	integer i, j, k;

	initial begin
		// weights, need row 1 at LSB because of skew buffer
		
		// identity matrix
		automatic logic [63:0] weights_col1_vector = 64'h00_00_00_00_00_00_00_38;
		automatic logic [63:0] weights_col2_vector = 64'h00_00_00_00_00_00_38_00;
		automatic logic [63:0] weights_col3_vector = 64'h00_00_00_00_00_38_00_00;
		automatic logic [63:0] weights_col4_vector = 64'h00_00_00_00_38_00_00_00;
		automatic logic [63:0] weights_col5_vector = 64'h00_00_00_38_00_00_00_00;
		automatic logic [63:0] weights_col6_vector = 64'h00_00_38_00_00_00_00_00;
		automatic logic [63:0] weights_col7_vector = 64'h00_38_00_00_00_00_00_00;
		automatic logic [63:0] weights_col8_vector = 64'h38_00_00_00_00_00_00_00;

		// custom matrix for top-level later
		// automatic logic [63:0] weights_col9_vector = 64'h3c_3c_3c_3c_3c_3c_3c_3c; // 1.5
		// automatic logic [63:0] weights_col10_vector = 64'h40_40_40_40_40_40_40_40; // 2
		// automatic logic [63:0] weights_col11_vector = 64'h44_44_44_44_44_44_44_44; // 3
		// automatic logic [63:0] weights_col12_vector = 64'h38_38_38_38_38_38_38_38; // 1 for all following
		// automatic logic [63:0] weights_col13_vector = 64'h38_38_38_38_38_38_38_38;
		// automatic logic [63:0] weights_col14_vector = 64'h38_38_38_38_38_38_38_38;
		// automatic logic [63:0] weights_col15_vector = 64'h38_38_38_38_38_38_38_38;
		// automatic logic [63:0] weights_col16_vector = 64'h38_38_38_38_38_38_38_40; // 1st row, last col is a 2!!!


		// inputs, need row 1 at LSB because of skew buffer, transposed

		// pyramid steps from left corner
		automatic logic [63:0] inputs_col1_vector = 64'h50_4E_4C_4A_48_44_40_38; // 8, 7, 6, 5, 4, 3, 2, 1
		automatic logic [63:0] inputs_col2_vector = 64'h51_50_4E_4C_4A_48_44_40; // 9, 8, 7, 6, 5, 4, 3, 2
		automatic logic [63:0] inputs_col3_vector = 64'h52_51_50_4E_4C_4A_48_44; // 10, 9, 8, 7, 6, 5, 4, 3
		automatic logic [63:0] inputs_col4_vector = 64'h53_52_51_50_4E_4C_4A_48; // 11, 10, 9, 8, 7, 6, 5, 4
		automatic logic [63:0] inputs_col5_vector = 64'h54_53_52_51_50_4E_4C_4A; // 12, 11, 10, 9, 8, 7, 6, 5
		automatic logic [63:0] inputs_col6_vector = 64'h55_54_53_52_51_50_4E_4C; // 13, 12, 11, 10, 9, 8, 7, 6
		automatic logic [63:0] inputs_col7_vector = 64'h56_55_54_53_52_51_50_4E; // 14, 13, 12, 11, 10, 9, 8, 7
		automatic logic [63:0] inputs_col8_vector = 64'h57_56_55_54_53_52_51_50; // 15, 14, 13, 12, 11, 10, 9, 8

		// 1-8 identical cols matrix
		automatic logic [63:0] inputs_2nd_matrix_vector = 64'h50_4e_4c_4a_48_44_40_38;
		// automatic logic [63:0] inputs_col10_vector = 64'h50_4e_4c_4a_48_44_40_38;
		// automatic logic [63:0] inputs_col11_vector = 64'h50_4e_4c_4a_48_44_40_38;
		// automatic logic [63:0] inputs_col12_vector = 64'h50_4e_4c_4a_48_44_40_38;
		// automatic logic [63:0] inputs_col13_vector = 64'h50_4e_4c_4a_48_44_40_38;
		// automatic logic [63:0] inputs_col14_vector = 64'h50_4e_4c_4a_48_44_40_38;
		// automatic logic [63:0] inputs_col15_vector = 64'h50_4e_4c_4a_48_44_40_38;
		// automatic logic [63:0] inputs_col16_vector = 64'h50_4e_4c_4a_48_44_40_38;


		// bias, all 1s
		automatic logic [63:0] bias_vector = 64'h40_40_40_40_40_40_40_40;
		// automatic logic [63:0] bias_vector = 64'h0;

		// expected answer after everything for matrix 1
		automatic logic [63:0] answer_vector_row_8 = 64'h5858575655545352;
		automatic logic [63:0] answer_vector_row_7 = 64'h5857565554535251;
		automatic logic [63:0] answer_vector_row_6 = 64'h5756555453525150;
		automatic logic [63:0] answer_vector_row_5 = 64'h565554535251504e;
		automatic logic [63:0] answer_vector_row_4 = 64'h5554535251504e4c;
		automatic logic [63:0] answer_vector_row_3 = 64'h54535251504e4c4a;
		automatic logic [63:0] answer_vector_row_2 = 64'h54535251504e4c4a;
		automatic logic [63:0] answer_vector_row_1 = 64'h5251504e4c4a4844;

		// expected answer matrix 2
		automatic logic [63:0] answer_vector_2nd_matrix = 64'h5251504e4c4a4844;

		n_rst = 1;
		reset_dut;
		i = 0;
		j = 0;
		k = 0;

		// check reset
		check_output(128'b0, 2'b0, 1'b1, "reset");
		@(negedge clk);

		// load weights
		set_tv(1'b1, weights_col8_vector, bias_vector, 64'b0, 3'b0, 2'b0, i++, "loading 8th col weights");
		set_tv(1'b1, weights_col7_vector, bias_vector, 64'b0, 3'b0, 2'b0, i++, "loading 7th col weights");
		set_tv(1'b1, weights_col6_vector, bias_vector, 64'b0, 3'b0, 2'b0, i++, "loading 6th col weights");
		set_tv(1'b1, weights_col5_vector, bias_vector, 64'b0, 3'b0, 2'b0, i++, "loading 5th col weights");
		set_tv(1'b1, weights_col4_vector, bias_vector, 64'b0, 3'b0, 2'b0, i++, "loading 4th col weights");
		set_tv(1'b1, weights_col3_vector, bias_vector, 64'b0, 3'b0, 2'b0, i++, "loading 3rd col weights");
		set_tv(1'b1, weights_col2_vector, bias_vector, 64'b0, 3'b0, 2'b0, i++, "loading 2nd col weights");
		set_tv(1'b1, weights_col1_vector, bias_vector, 64'b0, 3'b0, 2'b0, i++, "loading 1st col weights");

		// load 1st matrix inputs
		set_tv(1'b0, inputs_col8_vector, bias_vector, 64'b0, 3'd0, 2'b0, i++, "loading 8th col staggered inputs");
		set_tv(1'b0, inputs_col7_vector, bias_vector, 64'b0, 3'd0, 2'b0, i++, "loading 7th col staggered inputs");
		set_tv(1'b0, inputs_col6_vector, bias_vector, 64'b0, 3'd0, 2'b0, i++, "loading 6th col staggered inputs");
		set_tv(1'b0, inputs_col5_vector, bias_vector, 64'b0, 3'd0, 2'b0, i++, "loading 5th col staggered inputs");
		set_tv(1'b0, inputs_col4_vector, bias_vector, 64'b0, 3'd0, 2'b0, i++, "loading 4th col staggered inputs");
		set_tv(1'b0, inputs_col3_vector, bias_vector, 64'b0, 3'd0, 2'b0, i++, "loading 3rd col staggered inputs");
		set_tv(1'b0, inputs_col2_vector, bias_vector, 64'b0, 3'd0, 2'b0, i++, "loading 2nd col staggered inputs");
		set_tv(1'b0, inputs_col1_vector, bias_vector, 64'b0, 3'd0, 2'b0, i++, "loading 1st col staggered inputs");

		// zero out inputs
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, i++, "clear inputs 1");
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, i++, "clear inputs 2");
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, i++, "clear inputs 3");
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, i++, "clear inputs 4");
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, i++, "clear inputs 5");
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, i++, "clear inputs 6");

		k = i; // when outputs start to be valid (22 cycles)

		set_tv(1'b0, 64'b0, bias_vector, answer_vector_row_8, 3'd0, 2'b0, k++, "clear inputs 7");
		set_tv(1'b0, 64'b0, bias_vector, answer_vector_row_7, 3'd0, 2'b0, k++, "clear inputs 8");

		// load 2nd matrix inputs
		set_tv(1'b0, inputs_2nd_matrix_vector, bias_vector, answer_vector_row_6, 3'd0, 2'b0, k++, "loading 8th col 2nd matrix");
		set_tv(1'b0, inputs_2nd_matrix_vector, bias_vector, answer_vector_row_5, 3'd0, 2'b0, k++, "loading 7th col 2nd matrix");
		set_tv(1'b0, inputs_2nd_matrix_vector, bias_vector, answer_vector_row_4, 3'd0, 2'b0, k++, "loading 6th col 2nd matrix");
		set_tv(1'b0, inputs_2nd_matrix_vector, bias_vector, answer_vector_row_3, 3'd0, 2'b0, k++, "loading 5th col 2nd matrix");
		set_tv(1'b0, inputs_2nd_matrix_vector, bias_vector, answer_vector_row_2, 3'd0, 2'b0, k++, "loading 4th col 2nd matrix");
		set_tv(1'b0, inputs_2nd_matrix_vector, bias_vector, answer_vector_row_1, 3'd0, 2'b0, k++, "loading 3rd col 2nd matrix");
		set_tv(1'b0, inputs_2nd_matrix_vector, bias_vector, 64'b0, 3'd0, 2'b0, k++, "loading 2nd col 2nd matrix");
		set_tv(1'b0, inputs_2nd_matrix_vector, bias_vector, 64'b0, 3'd0, 2'b0, k++, "loading 1st col 2nd matrix");


		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, k++, "clear inputs 1");
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, k++, "clear inputs 2");
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, k++, "clear inputs 3");
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, k++, "clear inputs 4");
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, k++, "clear inputs 5");
		set_tv(1'b0, 64'b0, bias_vector, 64'b0, 3'd0, 2'b0, k++, "clear inputs 6");
		set_tv(1'b0, 64'b0, bias_vector, answer_vector_2nd_matrix, 3'd0, 2'b0, k++, "clear inputs 7");
		set_tv(1'b0, 64'b0, bias_vector, answer_vector_2nd_matrix, 3'd0, 2'b0, k++, "clear inputs 8");
		set_tv(1'b0, 64'b0, bias_vector, answer_vector_2nd_matrix, 3'd0, 2'b0, k++, "clear inputs 9");
		set_tv(1'b0, 64'b0, bias_vector, answer_vector_2nd_matrix, 3'd0, 2'b0, k++, "clear inputs 10");
		set_tv(1'b0, 64'b0, bias_vector, answer_vector_2nd_matrix, 3'd0, 2'b0, k++, "clear inputs 11");
		set_tv(1'b0, 64'b0, bias_vector, answer_vector_2nd_matrix, 3'd0, 2'b0, k++, "clear inputs 12");
		set_tv(1'b0, 64'b0, bias_vector, answer_vector_2nd_matrix, 3'd0, 2'b0, k++, "clear inputs 13");
		set_tv(1'b0, 64'b0, bias_vector, answer_vector_2nd_matrix, 3'd0, 2'b0, k++, "clear inputs 14");

		// don't care about outputs
		for (j = 0; j < i; j++) begin
			load_weights = test_vec[j].load_weights;
			inputs = test_vec[j].inputs;
			bias = test_vec[j].bias;
			activation_mode = test_vec[j].activation_mode;
			@(negedge clk);
			check_output(test_vec[j].corrected_activations, test_vec[j].infnan, 1'b0, test_vec[j].tag);
		end

		for (j = i; j < k; j++) begin
			load_weights = test_vec[j].load_weights;
			inputs = test_vec[j].inputs;
			bias = test_vec[j].bias;
			activation_mode = test_vec[j].activation_mode;
			@(negedge clk);
			check_output(test_vec[j].corrected_activations, test_vec[j].infnan, j < 31 && j > 37, test_vec[j].tag);
		end
		@(negedge clk);
		$finish;
	end
endmodule

/* verilator coverage_on */

