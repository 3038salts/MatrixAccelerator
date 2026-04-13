`timescale 1ns / 10ps
/* verilator coverage_off */

module tb_processing_elem ();

    localparam CLK_PERIOD = 10ns;

    logic clk, n_rst, load_weights;
	logic [15:0] data, partial_sum, data_out, result;
    processing_elem DUT (.*);

    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars;
    end

    // clockgen
    always begin
        clk = 0;
        #(CLK_PERIOD / 2.0);
        clk = 1;
        #(CLK_PERIOD / 2.0);
    end

    task reset_dut;
    begin
        n_rst = 0;
        load_weights = 0;
        data = 16'b0;
        partial_sum = 16'b0;
        @(posedge clk);
        @(posedge clk);
        @(negedge clk);
        n_rst = 1;
        @(posedge clk);
        @(posedge clk);
    end
    endtask

    task check_output;
		input logic [15:0] expected_data_out, expected_result;
		input string tag;
		begin
			if (data_out != expected_data_out || result != expected_result)
				$display("Test case failed for %s. Exp: %h, %h Got: %h, %h", tag, expected_data_out, expected_result, data_out, result);
		end
	endtask

    typedef struct {
		logic load_weights;
		logic [15:0] data, partial_sum, data_out, result;
		string tag;
	} testVector_t;

    testVector_t test_vec[10];

    task set_tv;
		input logic tv_load_weights;
		input logic [15:0] tv_data, tv_partial_sum, tv_data_out, tv_result;
		input integer idx;
		input string tv_tag;
	begin
		test_vec[idx].load_weights = tv_load_weights;
		test_vec[idx].data = tv_data;
		test_vec[idx].partial_sum = tv_partial_sum;
		test_vec[idx].data_out = tv_data_out;
		test_vec[idx].result = tv_result;
		test_vec[idx].tag = tv_tag;
	end
	endtask

    integer i, j;

    initial begin
        n_rst = 1;
        reset_dut;
        i = 0;
        j = 0;

        // check reset
        check_output(16'b0, 16'b0, "reset");
        @(negedge clk);

        // load weight 19.515625
        set_tv(1'b1, 16'h4ce1, 16'b0, 16'h4ce1, 16'b0, i, "load a weight");
        data = test_vec[i].data;
        load_weights = test_vec[i].load_weights;
        partial_sum = test_vec[i].partial_sum;
        @(negedge clk);
        check_output(test_vec[i].data_out, test_vec[i].result, test_vec[i].tag);
        i++;

        // load weight 0.75
        set_tv(1'b1, 16'h3a00, 16'b0, 16'h3a00, 16'b0, i, "load different weight");
        data = test_vec[i].data;
        load_weights = test_vec[i].load_weights;
        partial_sum = test_vec[i].partial_sum;
        @(negedge clk);
        check_output(test_vec[i].data_out, test_vec[i].result, test_vec[i].tag);
        i++;
        
        // load data 5
        set_tv(1'b0, 16'h4500, 16'b0, 16'h4500, 16'h4380, i, "load a data");
        data = test_vec[i].data;
        load_weights = test_vec[i].load_weights;
        partial_sum = test_vec[i].partial_sum;
        @(negedge clk);
        check_output(test_vec[i].data_out, test_vec[i].result, test_vec[i].tag);
        i++;

        // load data 3.5
        set_tv(1'b0, 16'h4300, 16'b0, 16'h4300, 16'h4140, i, "load different data");
        data = test_vec[i].data;
        load_weights = test_vec[i].load_weights;
        partial_sum = test_vec[i].partial_sum;
        @(negedge clk);
        check_output(test_vec[i].data_out, test_vec[i].result, test_vec[i].tag);
        i++;

        $finish;
    end
endmodule

/* verilator coverage_on */

