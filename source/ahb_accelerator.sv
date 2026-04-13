`timescale 1ns / 10ps

module ahb_accelerator (
    input logic clk, n_rst,
);
    logic load_weights;
    logic [63:0] inputs, bias, corrected_activations;
    logic [2:0] activation_mode;
    logic [1:0] infnan;
    systolic (.clk(clk), .n_rst(n_rst), .inputs(inputs), .bias(bias), .corrected_activations(corrected_activations), .activation_mode(activation_mode), .infnan(infnan));
    ahb_subordinate_accel ( 
        .clk(clk), .n_rst(n_rst), .hsel(hsel), .haddr(haddr), .htrans(htrans), .hburst(hburst), .hsize(hsize[1:0]), .hwrite(hwrite), .hwdata(hwdata), .busy(busy), .inference_done(inference_done), .weights_done(weights_done), .buffer_occ_err(buffer_occ_err), .overrun_err(overrun_err), .infnan(infnan), .accel_output(accel_output), .hrdata(hrdata), .hresp(hresp), .hready(hready), .weight_val(weight_val), .input_val(input_val), .bias_val(bias), .activation_mode(activation_mode), .start_inference(start_inference), .load_weights(load_weights), .output_ready(output_ready)
    );


endmodule

