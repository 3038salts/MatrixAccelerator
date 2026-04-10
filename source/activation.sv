`timescale 1ns / 10ps

module activation (
    input logic [2:0] control,
    input logic [15:0] preactivation,
    output logic [15:0] activations,
    output logic inf, nan
);
    localparam one = 16'h3c00, zero = 16'h0000;
    always_comb begin
        inf = 1'b0;
        nan = 1'b0;
        activations = 16'hFFFF;
        if (preactivation[14:10] == 5'b11111 & preactivation[9:0] == 10'd0) // inf
            inf = 1'b1;
        else if (preactivation[14:10] == 5'b11111) // NaN
            nan = 1'b1;
        else if (control == 3'd0) // ReLU
            activations = ~preactivation[15] ? preactivation : 16'd0;
        else if (control == 3'd1) // binary
            activations = ~preactivation[15] & preactivation[9:0] > 10'd0 ? one : zero;
        else if (control == 3'd3) begin // leaky ReLU
            if (~preactivation[15])
                activations = preactivation;
            else begin
                if (preactivation[14:10] > 5'd2)
                    activations = {preactivation[15], preactivation[14:10] - 5'd2, preactivation[9:0]};
                else // too small, goes to 0
                    activations = {preactivation[15], 15'd0};
            end
        end
        else // identity and undefined
            activations = preactivation;
    end
endmodule

