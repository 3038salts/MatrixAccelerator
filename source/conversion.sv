`timescale 1ns / 10ps

module conversion  (
    input logic [7:0] eight,
    output logic [15:0] sixteen
);

always_comb begin
    if (eight[6:3] == 4'd0) // zero case, ignore subnormal
        sixteen = {eight[7], 15'd0};
    else if (eight[6:3] == 4'd15) // inf or NaN
        sixteen = {eight[7], 5'd31, eight[2:0], 7'd0};
    else // normal
        sixteen = {eight[7], ({1'd0, eight[6:3]} + 5'd8), eight[2:0], 7'd0};
end
endmodule

