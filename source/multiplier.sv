`timescale 1ns / 10ps

module multiplier (
    input logic [15:0] data, weights,
    output logic [15:0] preresult
);
    logic sign;
    logic [5:0] presum, exp_sum, exp_adjust, exp;
    logic [21:0] product, normalized, rounded, mantissa;
    always_comb begin
        sign = data[15] ^ weights[15]; // 1 bit
        presum = 6'd0; // latch removal start
        exp_sum = 6'd0;
        exp_adjust = 6'd0;
        exp = 6'd0;
        product = 22'd0;
        normalized = 22'd0;
        rounded = 22'd0;
        mantissa = 22'd0; // latch removal end
        if ((data[14:10] == 5'd31 && data[9:0] != 10'd0) || (weights[14:10] == 5'd31 && weights[9:0] != 10'd0)) // either NaN
            preresult = {1'b0, 5'd31, 10'd1}; // NaN result
        else if (((data[14:10] == 5'd31 && data[9:0] == 10'd0) && (weights[14:10] == 5'd0 && weights[9:0] == 10'd0)) || ((data[14:10] == 5'd0 && data[9:0] == 10'd0) && (weights[14:10] == 5'd31 && weights[9:0] == 10'd0))) // infinity times 0
            preresult = {1'b0, 5'd31, 10'd1}; // NaN result
        else if ((data[14:10] == 5'd31 && data[9:0] == 10'd0) || (weights[14:10] == 5'd31 && weights[9:0] == 10'd0)) // inf times normal or inf (either inf due to order)
            preresult = {sign, 5'd31, 10'd0}; // inf result
        else if (data[14:0] == 15'd0 || weights[14:0] == 15'd0) // either 0
            preresult = {sign, 15'd0};
        else begin
            presum = {1'b0, data[14:10]} + {1'b0, weights[14:10]}; // 6 bits
            exp_sum = (presum <= 6'd15) ? 6'd0 : (presum - 6'd15); // 6 bits, no subnormal handling
            if (exp_sum == 6'd0) // too small, goes to 0
                preresult = {sign, 15'd0};
            else begin
                product = {1'b1, data[9:0]} * {1'b1, weights[9:0]}; // 22 bits
                normalized = product >> product[21]; // out of range [1, 2)
                exp_adjust = exp_sum + {5'd0, product[21]}; // out of range [1, 2)
                rounded = normalized + {11'd0, ((normalized[11] | |normalized[9:0]) & normalized[10]), 10'd0}; // rounding logic
                mantissa = rounded >> rounded[21]; // in case out of range [1, 2) again
                exp = exp_adjust + {5'd0, rounded[21]}; // in case out of range [1, 2) again
                if (exp >= 6'd31) // too big, goes to inf
                    preresult = {sign, 5'd31, 10'd0};
                else
                    preresult = {sign, exp[4:0], mantissa[19:10]};
            end
        end
    end
endmodule

