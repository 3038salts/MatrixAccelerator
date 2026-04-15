`timescale 1ns / 10ps
/* verilator coverage_off */

module tb_activation ();

    localparam CLK_PERIOD = 10ns;

    logic [2:0] control;
    logic [15:0] preactivation, activations;
    logic inf, nan;
    activation DUT (.*);

    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars;
    end

    logic clk, n_rst;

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
        control = 3'b0;
        preactivation = 16'b0;
        @(posedge clk);
        @(posedge clk);
        @(negedge clk);
        n_rst = 1;
        @(posedge clk);
        @(posedge clk);
    end
    endtask

    task check_output;
		input logic [15:0] expected_activations;
        input logic expected_inf, expected_nan;
		input string tag;
		begin
			if (activations != expected_activations ||
                inf != expected_inf ||
                nan != expected_nan) 
				$display("Test case failed for %s. Exp: %h %b %b Got: %h %b %b", tag, expected_activations,
                            expected_inf, expected_nan, activations, inf, nan);
		end
	endtask

    typedef struct {
		logic [2:0] control;
		logic [15:0] preactivation, activations;
        logic inf, nan;
		string tag;
	} testVector_t;

    testVector_t test_vec[10];

    task set_tv;
		input logic [2:0] tv_control;
        input logic [15:0] tv_preactivation, tv_activations;
        input logic tv_inf, tv_nan;
		input integer idx;
		input string tv_tag;
	begin
		test_vec[idx].control = tv_control;
		test_vec[idx].preactivation = tv_preactivation;
		test_vec[idx].activations = tv_activations;
        test_vec[idx].inf = tv_inf;
        test_vec[idx].nan = tv_nan;
		test_vec[idx].tag = tv_tag;
	end
	endtask

    integer i, j;
    localparam NaN = 16'h7C01;
	localparam posinf = 16'h7C00;
	localparam neginf = 16'hFC00;

    initial begin
        n_rst = 1;
        reset_dut;
        i = 0;
        j = 0;

        check_output(16'b0, 1'b0, 1'b0, "reset");
        @(negedge clk);

        // some negative number, ReLU
        set_tv(3'd0, 16'he796, 16'h0, 1'b0, 1'b0, i++, "negative, ReLU");
        // some positive number, ReLU
        set_tv(3'd0, 16'h5bc2, 16'h5bc2, 1'b0, 1'b0, i++, "positive, ReLU");

        // some negative number, binary
        set_tv(3'd1, 16'hd858, 16'h0, 1'b0, 1'b0, i++, "negative, binary");
        // some positive number, binary
        set_tv(3'd1, 16'h4dc6, 16'h3c00, 1'b0, 1'b0, i++, "positive, binary");

        // some negative number, identity
        set_tv(3'd2, 16'hca80, 16'hca80, 1'b0, 1'b0, i++, "negative, identity");
        // some positive number, identity
        set_tv(3'd2, 16'h5a90, 16'h5a90, 1'b0, 1'b0, i++, "positive, identity");

        // some negative number, leaky ReLU
        set_tv(3'd3, 16'hb36d, 16'hab6d, 1'b0, 1'b0, i++, "negative, leaky ReLU");
        // some positive number, leaky ReLU
        set_tv(3'd3, 16'h4dc6, 16'h4dc6, 1'b0, 1'b0, i++, "positive, leaky ReLU");

        // -inf, ReLU
        set_tv(3'd0, neginf, 16'hFFFF, 1'b1, 1'b0, i++, "-inf, ReLU");
        // NaN, none of the activation functions
        set_tv(3'd7, NaN, 16'hFFFF, 1'b0, 1'b1, i++, "NaN, none");
        // some negative number, none of the activation functions
        set_tv(3'd7, 16'hc27b, 16'hc27b, 1'b0, 1'b0, i++, "negative, none");

        for (j = 0; j < i; j++) begin
            control = test_vec[j].control;
            preactivation = test_vec[j].preactivation;
            @(negedge clk);
            check_output(test_vec[j].activations, test_vec[j].inf, test_vec[j].nan, test_vec[j].tag);
        end

        $finish;
    end
endmodule

/* verilator coverage_on */

