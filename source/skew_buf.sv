`timescale 1ns / 10ps

module skew_buf (
	input logic clk, n_rst, load_weights,
	input logic [63:0] inputs,
	output logic [63:0] stag_inputs
);
	logic [7:0] skew [6:0][6:0], next_skew [6:0][6:0];
	genvar i, j;
	generate
		for (i = 0; i < 7; i++) begin
			for (j = 0; j <= i; j++) begin
				always_ff @(posedge clk, negedge n_rst) begin
					if (~n_rst)
						skew[i][j] <= 8'b0;
					else
						skew[i][j] <= next_skew[i][j];
				end
				always_comb begin
					if (~load_weights) begin
						if (j == 0)
							next_skew[i][j] = inputs[(i + 1) * 8 + 7:(i + 1) * 8];
						else // move input data to next register
							next_skew[i][j] <= skew[i][j - 1];
					end
					else // stops the skew buffer from getting weight data
						next_skew[i][j] <= skew[i][j];
				end
			end
		end
	endgenerate
	always_comb begin
		if (load_weights)
			stag_inputs = inputs;
		else
			stag_inputs = {skew[6][6], skew[5][5], skew[4][4], skew[3][3], skew[2][2], skew[1][1], skew[0][0], inputs[7:0]};
	end
endmodule

