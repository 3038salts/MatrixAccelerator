`timescale 1ns / 10ps

module adder (
    input logic [15:0] partial_sum, preresult,
    output logic [15:0] next_result
);
    logic sign_diff, sign, keep;
    logic [10:0] mantissa_sum, mantissa_pre, mantissa_big, mantissa_small, mask;
    logic [4:0] exp_sum, exp_pre, diff;
    logic [5:0] exp, exp_norm, exp_final;
    logic [12:0] new_mantissa_b, new_mantissa_s;
    logic [13:0] preanswer, normalized;
    logic [3:0] shift;
    logic [14:0] rounded, mantissa_final;
    always_comb begin
        mantissa_sum = 11'b0; // remove latches begin
        mantissa_pre = 11'b0;
        exp_sum = 5'b0;
        exp_pre = 5'b0;
        sign = 1'b0;
        diff = 5'b0;
        mantissa_big = 11'b0;
        mantissa_small = 11'b0;
        new_mantissa_b = 13'b0;
        exp = 6'b0;
        new_mantissa_s = 13'b0;
        mask = 11'b0;
        keep = 1'b0;
        preanswer = 14'b0;
        normalized = 14'b0;
        exp_norm = 6'b0;
        shift = 4'b0;
        rounded = 15'b0;
        mantissa_final = 15'b0;
        exp_final = 6'b0; // remove latches end
        sign_diff = partial_sum[15] ^ preresult[15]; // 1 bit
        if ((partial_sum[14:10] == 5'd31 && partial_sum[9:0] != 10'd0) || (preresult[14:10] == 5'd31 && preresult[9:0] != 10'd0)) // either NaN
            next_result = {1'b0, 5'd31, 10'd1}; // NaN result
        else if ((partial_sum[14:10] == 5'd31 && partial_sum[9:0] == 10'd0) && (preresult[14:10] == 5'd31 && preresult[9:0] == 10'd0) && (sign_diff)) // opp inf
            next_result = {1'b0, 5'd31, 10'd1}; // NaN result
        else if (partial_sum[14:10] == 5'd31 && partial_sum[9:0] == 10'd0) // ± inf case 1
            next_result = {partial_sum[15], 5'd31, 10'd0}; // ± inf result
        else if (preresult[14:10] == 5'd31 && preresult[9:0] == 10'd0) // ± inf case 2
            next_result = {preresult[15], 5'd31, 10'd0}; // ± inf result
        else if (preresult[14:0] == 15'd0) // first 0
            next_result = partial_sum;
        else if (partial_sum[14:0] == 15'd0) // second 0
            next_result = preresult;
        else begin
            mantissa_sum = {1'b1, partial_sum[9:0]}; // 11 bits
            mantissa_pre = {1'b1, preresult[9:0]}; // 11 bits
            exp_sum = partial_sum[14:10]; // 5 bits
            exp_pre = preresult[14:10]; // 5 bits
            sign = exp_sum > exp_pre ? partial_sum[15] : exp_pre > exp_sum ? preresult[15] : mantissa_sum >= mantissa_pre ? partial_sum[15] : preresult[15]; // 1 bit
            diff = exp_sum > exp_pre ? exp_sum - exp_pre : exp_pre - exp_sum; // 5 bits
            mantissa_big = exp_sum > exp_pre ? mantissa_sum : mantissa_pre; // 11 bits
            mantissa_small = exp_sum > exp_pre? mantissa_pre : mantissa_sum; // 11 bits
            new_mantissa_b = {mantissa_big, 2'b0}; // 13 bits
            exp = exp_sum > exp_pre ? {1'b0, exp_sum} : {1'b0, exp_pre}; // 6 bits
            if (diff == 5'd0)
                new_mantissa_s = {mantissa_small, 2'b0}; // 13 bits
            else if (diff >= 5'd11) // difference too big to change result
                new_mantissa_s = 13'd0;
            else begin
                mask = (11'b1 << (diff - 1)) - 1; // 11 bits
                keep = |(mantissa_small & mask); // 1 bit
                new_mantissa_s = {mantissa_small >> diff, mantissa_small[diff - 1], keep}; // 13 bits
            end
            preanswer = sign_diff ? new_mantissa_b - new_mantissa_s : new_mantissa_b + new_mantissa_s; // 14 bits
            if (~sign_diff) begin
                normalized = preanswer[13] ? {1'b0, preanswer[13:2], |preanswer[1:0]} : preanswer ; // 14 bits
                exp_norm = exp + {5'b0, preanswer[13]};
            end
            else begin
                casez (preanswer[12:0]) // find leading 1
                    13'b1????????????: shift = 4'd0;
                    13'b01???????????: shift = 4'd1;
                    13'b001??????????: shift = 4'd2;
                    13'b0001?????????: shift = 4'd3;
                    13'b00001????????: shift = 4'd4;
                    13'b000001???????: shift = 4'd5;
                    13'b0000001??????: shift = 4'd6;
                    13'b00000001?????: shift = 4'd7;
                    13'b000000001????: shift = 4'd8;
                    13'b0000000001???: shift = 4'd9;
                    13'b00000000001??: shift = 4'd10;
                    13'b000000000001?: shift = 4'd11;
                    13'b0000000000001: shift = 4'd12;
                    default: shift = 4'd0; // zero result
                endcase
                normalized = preanswer << shift;
                exp_norm = exp - {2'b0, shift};
            end
            rounded = {1'b0, normalized} + {14'b0, ((normalized[2] || normalized[0]) && normalized[1])}; // rounding logic, 15 bits
            mantissa_final = rounded >> rounded[14]; // in case
            exp_final = exp_norm + {5'b0, rounded[14]}; // in case
            if (preanswer == 14'd0) // subtracted to 0
                next_result = {sign, 15'd0};
            else if (sign_diff && {2'b0, shift} >= exp) // subtraction magnitude too small, goes to 0
                next_result = {sign, 15'd0};
            else if (exp_final >= 6'd31) // too large/small, goes to inf
                next_result = {sign, 5'd31, 10'd0};
            else
                next_result = {sign, exp_final[4:0], mantissa_final[11:2]};
        end
    end
endmodule

