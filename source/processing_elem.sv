`timescale 1ns / 10ps

module processing_elem (
    input logic clk, n_rst, load_weights,
    input logic [15:0] data, partial_sum,
    output logic [15:0] data_out, result
);
    logic [15:0] weights, next_weights, next_result, presult, next_result;
    always_ff @(posedge clk, negedge n_rst)
        if (~n_rst) begin
            data_out <= 16'd0;
            weights <= 16'd0;
        end
        else begin
            data_out <= data;
            weights <= next_weights;
        end
        
    
    always_comb
        if (load_weights)
            next_weights = data_in;
        else
            next_weights = weights;
    
    multiplier


endmodule

