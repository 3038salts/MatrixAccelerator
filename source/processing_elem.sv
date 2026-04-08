`timescale 1ns / 10ps

module processing_elem (
    input logic clk, n_rst, load_weights,
    input logic [15:0] data, partial_sum,
    output logic [15:0] data_out, result
);
    logic [15:0] weights, next_weights, next_result, preresult;
    always_ff @(posedge clk, negedge n_rst) begin
        if (~n_rst) begin
            data_out <= 16'd0;
            weights <= 16'd0;
            result <= 16'd0;
        end
        else begin
            data_out <= data;
            weights <= next_weights;
            result <= next_result;
        end
    end
    always_comb begin
        if (load_weights)
            next_weights = data;
        else
            next_weights = weights;
    end
    
    multiplier mult (.data(data), .weights(weights), .preresult(preresult));
    adder add (.partial_sum(partial_sum), .preresult(preresult), .next_result(next_result));


endmodule

