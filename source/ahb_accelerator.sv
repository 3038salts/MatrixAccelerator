`timescale 1ns / 10ps

module ahb_accelerator #(
    // parameters
) (
    input logic clk, n_rst,
);
logic load_weights;
logic [63:0] inputs, bias, corrected_activations;
logic [2:0] activation_mode;
logic [1:0] infnan;
systolic (.*);



endmodule

