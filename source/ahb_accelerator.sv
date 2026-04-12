`timescale 1ns / 10ps

module ahb_accelerator (
    input logic clk, n_rst,
);
    logic load_weights;
    logic [63:0] inputs, bias, corrected_activations;
    logic [2:0] activation_mode;
    logic [1:0] infnan;
    systolic (.clk(clk), .n_rst(n_rst), .inputs(inputs), .bias(bias), .corrected_activations(corrected_activations), .activation_mode(activation_mode), .infnan(infnan));



endmodule

