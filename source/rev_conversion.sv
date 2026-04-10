`timescale 1ns / 10ps

module rev_conversion (
	input logic [15:0] sixteen,
	output logic [7:0] eight
);
	logic [3:0] rounded;
	logic [4:0] exp, exp_final;
	always_comb begin
		rounded = 4'd0;
		exp = 5'd0;
		exp_final = 5'd0;
		if (sixteen[14:10] <= 5'd8) // zero case, ignore subnormal
			eight = {sixteen[15], 7'd0};
		else if (sixteen[14:10] == 5'd31 && sixteen[9:0] != 10'd0) // NaN
			eight = {sixteen[15], 4'd15, 3'd1};
		else if (sixteen[14:10] >= (5'd15 + 5'd8)) // inf
			eight = {sixteen[15], 4'd15, 3'd0};
		else begin // normal or rounds up to inf
			rounded = {1'b0, sixteen[9:7]} + {3'd0, ((sixteen[7] | |sixteen[5:0]) & sixteen[6])}; // 4 bits
			exp = sixteen[14:10] + {4'd0, rounded[3]}; // 5 bits
			if (exp >= (5'd15 + 5'd8))
				eight = {sixteen[15], 4'd15, 3'd0};
			else begin
				exp_final = exp - 5'd8; // 5 bits
				eight = {sixteen[15], exp_final[3:0], rounded[2:0]};
			end
		end
	end
endmodule

