`timescale 1ns / 10ps

module systolic (
	input logic clk, n_rst, load_weights,
	input logic [63:0] inputs, bias,
	input logic [2:0] activation_mode,
	output logic [63:0] corrected_activations,
	output logic [1:0] infnan
);
	logic [63:0] stag_inputs, activations_con, corrected;
	logic [15:0] data [7:0][7:0], partial_sum_out [7:0][7:0];
	logic [127:0] outputs, new_bias, preactivations, activations;
	logic [7:0] inf, nan;
	skew_buf skewer (.clk(clk), .n_rst(n_rst), .load_weights(load_weights), .inputs(inputs), .stag_inputs(stag_inputs)); // stagger inputs, input[7:0] is input 1 etc.
	genvar row;
	generate // convert all 8-bit inputs to 16-bit
		for (row = 0; row < 8; row++) begin : gen_convert_input
			conversion con (.eight(stag_inputs[row * 8 + 7:row * 8]), .sixteen(data[row][0]));
		end
	endgenerate
	genvar r, c;
	generate
		for (r = 0; r < 8; r++) begin : processing_elements_row
			for (c = 0; c < 8; c++) begin : processing_elements_column
				if (r == 0 && c != 7)
					processing_elem pe (.clk(clk), .n_rst(n_rst), .load_weights(load_weights), .data(data[r][c]), .partial_sum(16'b0), .data_out(data[r][c + 1]), .result(partial_sum_out[r][c]));
				else if (r == 0 && c == 7)
					processing_elem pe (.clk(clk), .n_rst(n_rst), .load_weights(load_weights), .data(data[r][c]), .partial_sum(16'b0), .data_out(), .result(partial_sum_out[r][c]));
				else if (c == 7)
					processing_elem pe (.clk(clk), .n_rst(n_rst), .load_weights(load_weights), .data(data[r][c]), .partial_sum(partial_sum_out[r - 1][c]), .data_out(), .result(partial_sum_out[r][c]));
				else
					processing_elem pe (.clk(clk), .n_rst(n_rst), .load_weights(load_weights), .data(data[r][c]), .partial_sum(partial_sum_out[r - 1][c]), .data_out(data[r][c + 1]), .result(partial_sum_out[r][c]));
			end
		end
	endgenerate
	assign outputs = {partial_sum_out[7][0], partial_sum_out[7][1], partial_sum_out[7][2], partial_sum_out[7][3], partial_sum_out[7][4], partial_sum_out[7][5], partial_sum_out[7][6], partial_sum_out[7][7]};
	genvar x;
	generate // convert all 8-bit biases to 16-bit
		for (x = 0; x < 8; x++) begin : gen_convert_bias
			conversion con_bias (.eight(bias[x * 8 + 7:x * 8]), .sixteen(new_bias[x * 16 + 15:x * 16]));
		end
	endgenerate
	genvar b;
	generate
		for (b = 0; b < 8; b++) begin : bias_adder
			adder bias_adder (.partial_sum(outputs[b * 16 + 15:b * 16]), .preresult(new_bias[b * 16 + 15:b * 16]), .next_result(preactivations[b * 16 + 15:b * 16]));
		end
	endgenerate
	genvar a;
	generate
		for (a = 0; a < 8; a++) begin : activation_modules
			activation act (.control(activation_mode), .preactivation(preactivations[a * 16 + 15:a * 16]), .activations(activations[a * 16 + 15:a * 16]), .inf(inf[a]), .nan(nan[a]));
		end
	endgenerate
	assign infnan = {|inf, |nan};
	genvar rev;
	generate // convert all 16-bit outputs back to 8-bit
		for (rev = 0; rev < 8; rev++) begin : gen_reverse_conversion
			rev_conversion reverse (.sixteen(activations[rev * 16 + 15:rev * 16]), .eight(activations_con[rev * 8 + 7:rev * 8]));
		end
	endgenerate
	skew_buf unstag (.clk(clk), .n_rst(n_rst), .load_weights(1'b0), .inputs(activations_con), .stag_inputs(corrected));
	assign corrected_activations = {corrected[7:0], corrected[15:8], corrected[23:16], corrected[31:24], corrected[39:32], corrected[47:40], corrected[55:48], corrected[63:56]};
endmodule

