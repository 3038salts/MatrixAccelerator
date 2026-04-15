`timescale 1ns / 10ps

module ahb_accelerator (
    input logic clk, n_rst,
    input logic hsel,
    input logic [9:0] haddr,
    input logic [1:0] htrans,
    input logic [2:0] hburst,
    input logic [1:0] hsize,
    input logic hwrite,
    input logic [63:0] hwdata,
    output logic [63:0] hrdata,
    output logic hresp,
    output logic hready
);
    logic load_weights;
    logic [1:0] infnan;

    logic [63:0] weight_val, input_val, bias_val, accel_output;
    logic [1:0] activation_mode;
    logic weight_written, input_written, output_read;
    logic start_inference;
    logic busy, weights_done, inference_done, output_ready;
    logic buf_occ_err, overrun_err, busy_blocked_err;

    logic [63:0] sys_inputs, sys_bias, corrected_activations;
    logic load_weights_sys;
    logic [2:0] sys_act_mode;
    logic outputs_unread;

     ahb_subordinate_accel ahb_sub (
        .clk(clk),
        .n_rst(n_rst),
        .hsel(hsel),
        .haddr(haddr),
        .htrans(htrans),
        .hburst(hburst),
        .hsize(hsize),
        .hwrite(hwrite),
        .hwdata(hwdata),
        .busy(busy),
        .inference_done(inference_done),
        .weights_done(weights_done),
        .buffer_occ_err(buf_occ_err),
        .infnan(infnan),
        .accel_output(accel_output),
        .overrun_err(overrun_err),
        .output_ready(outputs_unread),
        .hrdata(hrdata),
        .hresp(hresp),
        .hready(hready),
        .weight_val(weight_val),
        .input_val(input_val),
        .bias_val(bias_val),
        .activation_mode(activation_mode),
        .start_inference(start_inference),
        .load_weights(load_weights),
        .weight_written(weight_written),
        .input_written(input_written),
        .output_read(output_read)
    );

    controller ctrl (
        .clk(clk),
        .n_rst(n_rst),
        .weight_val(weight_val),
        .input_val(input_val),
        .bias_val(bias_val),
        .activation_mode(activation_mode),
        .weight_written(weight_written),
        .input_written(input_written),
        .load_weights(load_weights),
        .start_inference(start_inference),
        .output_read(output_read),
        .corrected_activations(corrected_activations),
        .busy(busy),
        .weights_done(weights_done),
        .inference_done(inference_done),
        .accel_output(accel_output),
        .buf_occ_err(buf_occ_err),
        .overrun_err(overrun_err),
        .busy_blocked_err(busy_blocked_err),
        .outputs_unread(outputs_unread),
        .sys_inputs(sys_inputs),
        .load_weights_sys(load_weights_sys),
        .sys_bias(sys_bias),
        .sys_act_mode(sys_act_mode)
    );

    systolic sys_array (
        .clk(clk),
        .n_rst(n_rst),
        .load_weights(load_weights_sys),
        .inputs(sys_inputs),
        .bias(sys_bias),
        .activation_mode(sys_act_mode),
        .corrected_activations(corrected_activations),
        .infnan(infnan)
    );

endmodule

