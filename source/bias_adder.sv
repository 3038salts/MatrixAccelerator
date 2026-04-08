`timescale 1ns / 10ps

module bias_adder (
    input logic [7:0] outputs, bias,
    output logic [7:0] preactivation
);
    adder(.partial_sum(outputs), .preresult(bias), .next_result(preactivation));
endmodule

