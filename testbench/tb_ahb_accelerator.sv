`timescale 1ns / 10ps
/* verilator coverage_off */

module tb_ahb_accelerator();

	localparam CLK_PERIOD = 10ns;
	localparam TIMEOUT = 1000;

	localparam BURST_SINGLE = 3'd0;
	localparam BURST_INCR   = 3'd1;
	localparam BURST_WRAP4  = 3'd2;
	localparam BURST_INCR4  = 3'd3;
	localparam BURST_WRAP8  = 3'd4;
	localparam BURST_INCR8  = 3'd5;
	localparam BURST_WRAP16 = 3'd6;
	localparam BURST_INCR16 = 3'd7;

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
		@(posedge clk);
		@(posedge clk);
		@(negedge clk);
		n_rst = 1;
		@(negedge clk);
		@(negedge clk);
	end
	endtask

	logic hsel;
	logic [9:0] haddr;
	logic [1:0] htrans;
	logic [1:0] hsize;
	logic hwrite;
	logic [63:0] hwdata;
	logic [2:0] hburst;
	logic [63:0] hrdata;
	logic hresp;
	logic hready;
	integer test_num, pass_count, fail_count, cycle_count;
	logic [63:0] read_data;
	logic [7:0] status_byte;
	logic all_pass;

	// bus model connections
	ahb_model_updated #(
		.DATA_WIDTH(8),
		.ADDR_WIDTH(10)
	) BFM (
		// accelerator top-level connections
		.clk(clk),
		.hsel(hsel),
		.haddr(haddr),
		.hsize(hsize),
		.htrans(htrans),
		.hburst(hburst),
		.hwrite(hwrite),
		.hwdata(hwdata),
		.hrdata(hrdata),
		.hresp(hresp),
		.hready(hready)
	);

	ahb_accelerator DUT (
		.clk(clk),
		.n_rst(n_rst),
		.hsel(hsel),
		.haddr(haddr),
		.htrans(htrans),
		.hburst(hburst),
		.hsize(hsize),
		.hwrite(hwrite),
		.hwdata(hwdata),
		.hrdata(hrdata),
		.hready(hready),
		.hresp(hresp)
	);

	// Supporting Tasks
	task reset_model;
		BFM.reset_model();
	endtask

	// Read from a register without checking the value
	task enqueue_poll (
		input logic [9:0] addr,
		input logic [1:0] size
	);
		logic [63:0] data [];
		begin
			data = new[1];
			data[0] = {64'hXXXX};
			//              Fields: hsel,  R/W, addr, data, exp err,         size, burst, chk prdata or not
			BFM.enqueue_transaction(1'b1, 1'b0, addr, data,    1'b0, {1'b0, size},  3'b0,            1'b0);
		end
	endtask

	// Read from a register until a requested value is observed
	task poll_until (
		input logic [9:0] addr,
		input logic [1:0] size,
		input logic [63:0] data
	);
		int iters;
		begin
			for (iters = 0; iters < TIMEOUT; iters++) begin
				enqueue_poll(addr, size);
				execute_transactions(1);
				if(BFM.get_last_read() == data) break;
			end
			if (iters >= TIMEOUT) begin
				$error("Bus polling timeout hit.");
			end
		end
	endtask

	// Read Transaction, verifying a specific value is read
	task enqueue_read (
		input logic [9:0] addr,
		input logic [1:0] size,
		input logic [63:0] exp_read
	);
		logic [63:0] data [];
		begin
			data = new[1];
			data[0] = exp_read;
			BFM.enqueue_transaction(1'b1, 1'b0, addr, data, 1'b0, {1'b0, size}, 3'b0, 1'b1);
		end
	endtask

	// Write Transaction
	task enqueue_write (
		input logic [9:0] addr,
		input logic [1:0] size,
		input logic [63:0] wdata
	);
		logic [63:0] data [];
		begin
			data = new[1];
			data[0] = wdata;
			BFM.enqueue_transaction(1'b1, 1'b1, addr, data, 1'b0, {2'b0, size}, 3'b0, 1'b0);
		end
	endtask

	// Write Transaction Intended for a different subordinate from yours
	task enqueue_fakewrite (
		input logic [9:0] addr,
		input logic [1:0] size,
		input logic [63:0] wdata
	);
		logic [63:0] data [];
		begin
			data = new[1];
			data[0] = wdata;
			BFM.enqueue_transaction(1'b0, 1'b1, addr, data, 1'b0, {1'b0, size}, 3'b0, 1'b0);
		end
	endtask

	// Create a burst read of size based on the burst type.
	// If INCR, burst size dependent on dynamic array size
	task enqueue_burst_read (
		input logic [9:0] base_addr,
		input logic [1:0] size,
		input logic [2:0] burst,
		input logic [63:0] data []
	);
		BFM.enqueue_transaction(1'b1, 1'b0, base_addr, data, 1'b0, {1'b0, size}, burst, 1'b1);
	endtask

	// Create a burst write of size based on the burst type.
	task enqueue_burst_write (
		input logic [9:0] base_addr,
		input logic [1:0] size,
		input logic [2:0] burst,
		input logic [63:0] data []
	);
		BFM.enqueue_transaction(1'b1, 1'b1, base_addr, data, 1'b0, {1'b0, size}, burst, 1'b1);
	endtask

	// Run n transactions, where a k-beat burst counts as k transactions.
	task execute_transactions (
		input int num_transactions
	);
		BFM.run_transactions(num_transactions);
	endtask

	task enqueue_write_err (
		input logic [9:0] addr,
		input logic [1:0] size,
		input logic [63:0] wdata
	);
		logic [63:0] data [];
	begin
		data = new[1];
		data[0] = wdata;
		BFM.enqueue_transaction(1'b1, 1'b1, addr, data, 1'b1, {1'b0, size}, 3'b0, 1'b0);
	end
	endtask

	task enqueue_read_err (
		input logic [9:0] addr,
		input logic [1:0] size,
		input logic [63:0] exp_read
	);
		logic [63:0] data [];
	begin
		data = new[1];
		data[0] = exp_read;
		BFM.enqueue_transaction(1'b1, 1'b0, addr, data, 1'b1, {1'b0, size}, 3'b0, 1'b1);
	end
	endtask

	// Finish the current transaction
	task finish_transactions();
		BFM.wait_done();
	endtask

	task wait_for_inference_complete;
		logic timeout;
   	begin
		timeout = 0;
		while (DUT.ctrl.inference_done != 1'b1) begin
			@(posedge clk);
			timeout = timeout + 1;
			if (timeout > 1000) begin
				$error("TIMEOUT waiting for inference_done");
				break;
		   	end
		end
	   	@(posedge clk);
		timeout = 0;
		while (DUT.busy == 1'b1) begin
			@(posedge clk);
			timeout = timeout + 1;
			if (timeout > 1000) begin
				$error("TIMEOUT waiting for busy to de-assert");
				break;
			end
		end
		@(posedge clk);
	end
   	endtask

	task ahb_write64 (
		input logic [9:0] addr,
		input logic [63:0] data
	);
		logic [63:0] d[];
		integer timeout;
	begin
		d = new[1];
		d[0] = data;
		BFM.enqueue_transaction(1'b1, 1'b1, addr, d, 1'b0, 3'd3, 3'd0, 1'b0);
		BFM.run_transactions(1);
		BFM.wait_done();
		timeout = 0;
		while (DUT.ctrl.curr_state != DUT.ctrl.IDLE) begin
			@(posedge clk);
			timeout = timeout + 1;
			if (timeout > 1000) begin
				$error("TIMEOUT waiting for controller IDLE");
				break;
			end
		end
		@(posedge clk);
	end
	endtask

	task ahb_write8 (
		input logic [9:0] addr,
		input logic [7:0] data
	);
		logic [63:0] d[];
	begin
		d = new[1];
		d[0] = {56'd0, data};
		BFM.enqueue_transaction(1'b1, 1'b1, addr, d, 1'b0, 3'd0, 3'd0, 1'b0);
		BFM.run_transactions(1);
		BFM.wait_done();
	end
	endtask

	task wait_not_busy;
		input logic [7:0] status;
		input logic timeout;
	begin
		timeout = 1'b0;
		status = 8'hFF;
		while (status[1]) begin
			ahb_read8(10'h23, status);
			timeout = timeout + 1;
			if (timeout > 1000) begin
				$error("TIMEOUT waiting for busy=0");
				break;
			end
		end
	end
	endtask

	task ahb_read64 (
		input logic [9:0] addr,
		output logic [63:0] data
	);
		logic [63:0] d[];
	begin
		d = new[1];
		d[0] = 64'd0;
		BFM.enqueue_transaction(1'b1, 1'b0, addr, d, 1'b0, 3'd3, 3'd0, 1'b0);
		BFM.run_transactions(1);
		BFM.wait_done();
		data = BFM.get_last_read();
	end
	endtask

	task ahb_read8 (
		input logic [9:0] addr,
		output logic [7:0] data
	);
		logic [63:0] d[];
		logic [63:0] full;
	begin
		d = new[1];
		d[0] = 64'd0;
		BFM.enqueue_transaction(1'b1, 1'b0, addr, d, 1'b0, 3'd0, 3'd0, 1'b0);
		BFM.run_transactions(1);
		BFM.wait_done();
		full = BFM.get_last_read();
		data = full[addr[2:0] * 8 +: 8];
	end
	endtask

	task ahb_write_raw (
		input logic [9:0] addr,
		input logic [63:0] data,
		input logic [2:0] size
	);
		logic [63:0] d[];
	begin
		d = new[1];
		d[0] = data;
		BFM.enqueue_transaction(1'b1, 1'b1, addr, d, 1'b0, size, 3'd0, 1'b0);
		BFM.run_transactions(1);
		BFM.wait_done();
		repeat (4) @(posedge clk);
	end
	endtask

	task ahb_read_raw (
		input logic [9:0] addr,
		output logic [63:0] data,
		input logic [2:0] size
	);
		logic [63:0] d[];
	begin
		d = new[1];
		d[0] = 64'd0;
		BFM.enqueue_transaction(1'b1, 1'b0, addr, d, 1'b0, size, 3'd0, 1'b0);
		BFM.run_transactions(1);
		BFM.wait_done();
		data = BFM.get_last_read();
		repeat (4) @(posedge clk);
	end
	endtask

	task ahb_write_raw_err (
		input logic [9:0] addr,
		input logic [63:0] data,
		input logic [2:0] size
	);
		logic [63:0] d[];
	begin
		d = new[1];
		d[0] = data;
		BFM.enqueue_transaction(1'b1, 1'b1, addr, d, 1'b1, size, 3'd0, 1'b0);
		BFM.run_transactions(1);
		BFM.wait_done();
		repeat (4) @(posedge clk);
	end
	endtask

	task ahb_read_raw_err (
		input logic [9:0] addr,
		output logic [63:0] data,
		input logic [2:0] size
	);
		logic [63:0] d[];
	begin
		d = new[1];
		d[0] = 64'd0;
		BFM.enqueue_transaction(1'b1, 1'b0, addr, d, 1'b1, size, 3'd0, 1'b0);
		BFM.run_transactions(1);
		BFM.wait_done();
		data = BFM.get_last_read();
		repeat (4) @(posedge clk);
	end
	endtask

	task write_identity_weights;
	begin
		ahb_write64(10'h00, {8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h38});
		ahb_write64(10'h00, {8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h38,8'h00});
		ahb_write64(10'h00, {8'h00,8'h00,8'h00,8'h00,8'h00,8'h38,8'h00,8'h00});
		ahb_write64(10'h00, {8'h00,8'h00,8'h00,8'h00,8'h38,8'h00,8'h00,8'h00});
		ahb_write64(10'h00, {8'h00,8'h00,8'h00,8'h38,8'h00,8'h00,8'h00,8'h00});
		ahb_write64(10'h00, {8'h00,8'h00,8'h38,8'h00,8'h00,8'h00,8'h00,8'h00});
		ahb_write64(10'h00, {8'h00,8'h38,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00});
		ahb_write64(10'h00, {8'h38,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00});
	end
	endtask

	task load_weights;
	begin
		ahb_write8(10'h22, 8'h02);
		poll_not_busy();
	end
	endtask

	task poll_not_busy;
		logic [7:0] status;
		logic timeout;
	begin
		timeout = 0;
		status = 8'hFF;
		while (status[1]) begin
			ahb_read8(10'h23, status);
			timeout++;
			if (timeout > 1000) begin
				$error("TIMEOUT waiting for busy=0");
				break;
			end
		end
	end
	endtask

	task poll_done;
		logic [7:0] status;
		logic timeout;
	begin
		timeout = 0;
		status = 8'h00;
		while (!status[0]) begin
			ahb_read8(10'h23, status);
			timeout++;
			if (timeout > 500) break;
		end
	end
	endtask

	task poll_done_long;
		logic [7:0] status;
		logic timeout;
	begin
		timeout = 0;
		status = 8'h00;
		while (!status[0]) begin
			ahb_read8(10'h23, status);
			timeout++;
			if (timeout > 5000) break;
		end
	end
	endtask

	task poll_until_byte (
		input logic [9:0] addr,
		input logic [1:0] size,
		input logic [7:0] exp_byte
	);
		integer iters;
		logic [63:0] data;
		logic [7:0] byte_val;
		begin
			for (iters = 0; iters < TIMEOUT; iters++) begin
				enqueue_poll(addr, size);
				execute_transactions(1);
				data = BFM.get_last_read();
				byte_val = (data >> (8 * addr[2:0])) & 8'hFF;
				if (byte_val == exp_byte) break;
			end
			if (iters >= TIMEOUT) begin
				$error("Byte poll timeout at addr %h. Expected %h, got %h",
					addr, exp_byte, byte_val);
			end
		end
	endtask

	logic [63:0] data [];

	integer i;

	localparam NaN_8 = 8'h79;
	localparam posinf_8 = 8'h78;
	localparam neginf_8 = 8'hf8;

	// 8 identical columns for inputs
	localparam inputs_col_vector = 64'h3c_43_44_49_4a_4c_4f_50; // 1.5, 2.75, 3, 4.5, 5, 6, 7.5, 8

	// weights
	localparam weights_col1_vector = 64'h3c_3c_3c_3c_3c_3c_3c_3c; // 1.5 all
	localparam weights_col2_vector = 64'h40_40_40_40_40_40_40_40; // 2 all
	localparam weights_col3_vector = 64'h44_44_44_44_44_44_44_44; // 3 all
	localparam weights_col4to7_vector = 64'h38_38_38_38_38_38_38_38; // 1 all
	localparam weights_col8_vector = 64'h40_38_38_38_38_38_38_38; // 2 then all row !!!

	// identical biases
	localparam bias_vector = 64'hd6_d6_d6_d6_d6_d6_d6_d6; // -14 all

	// expected outputs
	localparam output_col1_vector = 64'h4a_5a_5c_62_64_67_69_6a; // 5, 20, 23, 41, 47, 59, 77, 83
	localparam output_col2_vector = 64'h53_60_61_67_68_6a_6d_6e; // 11, 31, 35, 59, 67, 83, 107, 115
	localparam output_col3_vector = 64'h5c_65_67_6c_6d_70_72_73; // 23, 53, 59, 95, 107, 131, 167, 179
	localparam output_col4to7_vector = 64'h00_51_53_5c_5e_61_64_65; // 0, 9, 11, 23, 27, 35, 47, 51
	localparam output_col8_vector = 64'h30_54_56_5e_60_62_66_67; // 0.5, 11.75, 14, 27.5, 32, 41, 54.5, 59

	initial begin
		n_rst = 1;
		i = 0;
		reset_model();
		reset_dut();

		// test 1
		test_num = 1;
		$display("\nTEST %0d: 8 vectors basic", test_num);
		reset_dut();
		write_identity_weights();
		load_weights();
		ahb_write64(10'h10, 64'h0);
		ahb_write8 (10'h24, 8'h02);
		// write inputs
		ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
		ahb_write64(10'h08, {8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40});
		ahb_write64(10'h08, {8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44});
		ahb_write64(10'h08, {8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48});
		ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
		ahb_write64(10'h08, {8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40});
		ahb_write64(10'h08, {8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44});
		ahb_write64(10'h08, {8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48});

		ahb_write8 (10'h22, 8'h01);
		poll_done();
		all_pass = 1'b1;

		ahb_read64(10'h18, read_data);
		if (read_data != 64'h3838383838383838)
			all_pass = 1'b0;
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4040404040404040)
			all_pass = 1'b0;
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4444444444444444)
			all_pass = 1'b0;
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4848484848484848)
			all_pass = 1'b0;
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h3838383838383838)
			all_pass = 1'b0;
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4040404040404040)
			all_pass = 1'b0;
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4444444444444444)
			all_pass = 1'b0;
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4848484848484848)
			all_pass = 1'b0;

		if (all_pass) begin
			$display("pass"); pass_count++; end
		else begin
			$error("fail");  fail_count++; end

		test_num = 2;
		$display("\nTEST %0d: error register tests", test_num);

		reset_model();
		reset_dut();
		all_pass = 1'b1;

		ahb_read64(10'h20, read_data);
		if (read_data[7:0] != 8'h00)
			all_pass = 1'b0;

		ahb_read8(10'h21, status_byte);
		if (status_byte != 8'h00)
			all_pass = 1'b0;
		
		ahb_write_raw_err(10'h18, 64'hDECAFBADDECAFBED, 3'd3);

		ahb_read64(10'h18, read_data);
		if (read_data != 64'h0)
			all_pass = 1'b0;
		
		//write-only violation
		ahb_write64(10'h08, 64'hCAFECAFECAFECAFE);

		ahb_read_raw_err(10'h08, read_data, 3'd3);
		if (read_data != 64'h0)
			all_pass = 1'b0;
		
		//alignment error, halfword write to bias address (odd)
		ahb_write64(10'h10, 64'h3838383838383838);

		ahb_write_raw_err(10'h11, 64'hCAFE, 3'd1);

		ahb_read64(10'h10, read_data);
		if (read_data != 64'h3838383838383838)
			all_pass = 1'b0;

		if (all_pass) begin
			$display("pass"); pass_count++; end
		else begin
			$error("fail");  fail_count++; end

		test_num = 3;
		$display("\nTEST %0d: AHB burst tests", test_num);

		reset_model();
		reset_dut();
		all_pass = 1'b1;

		//INCR4 write to bias
		$write("INCR4 WRITE TO BIAS\n");
		enqueue_write(10'h10, 2'd3, 64'h0);
		execute_transactions(1); finish_transactions();

		data = new[4];
		data[0] = 64'hAA;
		data[1] = 64'hBB;
		data[2] = 64'hCC;
		data[3] = 64'hDD;
		enqueue_burst_write(10'h10, 2'd0, BURST_INCR4, data);
		execute_transactions(4); finish_transactions();

		enqueue_read(10'h10, 2'd3, 64'h00000000DDCCBBAA);
		execute_transactions(1); finish_transactions();
		if (all_pass) begin
			$display("pass"); pass_count++; end
		else begin
			$error("fail");  fail_count++; end

		//burst: INCR write to bias, variable length
		$write("VARIABLE LENGTH INCR WRITES\n");
		enqueue_write(10'h10, 2'd3, 64'h0);
		execute_transactions(1); finish_transactions();

		data = new[3];
		data[0] = 64'h11;
		data[1] = 64'h22;
		data[2] = 64'h33;
		enqueue_burst_write(10'h10, 2'd0, BURST_INCR, data);
		execute_transactions(3); finish_transactions();
		
		enqueue_read(10'h10, 2'd3, 64'h0000000000332211);
		execute_transactions(1); finish_transactions();

		if (all_pass) begin
			$display("pass"); pass_count++; end
		else begin
			$error("fail");  fail_count++; end

		//burst: WRAP4 write
		$write("WRAP4 WRITE TO BIAS\n");
		enqueue_write(10'h10, 2'd3, 64'h0807060504030201);
		execute_transactions(1); finish_transactions();

		data = new[4];
		data[0] = 64'h03;
		data[1] = 64'h04;
		data[2] = 64'h01;
		data[3] = 64'h02;
		enqueue_burst_write(10'h10, 2'd0, BURST_WRAP4, data);
		execute_transactions(4); finish_transactions(); 

		enqueue_read(10'h10, 2'd3, 64'h0807060502010403);
		execute_transactions(1); finish_transactions();

		if (all_pass) begin
			$display("pass"); pass_count++; end
		else begin
			$error("fail");  fail_count++; end

		//burst: INCR8 write
		$write("INCR8 WRITE TO BIAS\n");
		enqueue_write(10'h10, 2'd3, 64'h0);
		execute_transactions(1); finish_transactions();

		data = new[8];
		data[0] = 64'h10; 
		data[1] = 64'h11;
		data[2] = 64'h12;
		data[3] = 64'h13;
		data[4] = 64'h14;
		data[5] = 64'h15;
		data[6] = 64'h16;
		data[7] = 64'h17;
		enqueue_burst_write(10'h10, 2'd0, BURST_INCR8, data);
		execute_transactions(8); finish_transactions(); 
		
		enqueue_read(10'h10, 2'd3, 64'h1716151413121110);
		execute_transactions(1); finish_transactions();

		if (all_pass) begin
			$display("pass"); pass_count++; end
		else begin
			$error("fail");  fail_count++; end


		test_num = 4;
		$display("\ntest %0d: load 8 weights", test_num);
		reset_dut();
		for (i = 0; i < 8; i++)
			ahb_write64(10'h00, {8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40});
		load_weights();
		ahb_write64(10'h10, 64'h0);
		ahb_write8(10'h24, 8'h02);
		ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
		ahb_write8(10'h22, 8'h01);
		poll_done();
		ahb_read64(10'h18, read_data);
		$display("output=%h (exp %h = 16.0)", read_data, 64'h5858585858585858);
		if (read_data == 64'h5858585858585858) begin
			$display("pass");
			pass_count++; 
		end
		else begin
			$error("fail");
			fail_count++;
		end

		test_num = 5;
		$display("\ntest %0d: 8 different input vectors", test_num);
		reset_dut();
		write_identity_weights();
		load_weights();
		ahb_write64(10'h10, 64'h0);
		ahb_write8 (10'h24, 8'h02);
		ahb_write64(10'h08, {8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38,8'h38});
		ahb_write64(10'h08, {8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40,8'h40});
		ahb_write64(10'h08, {8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44,8'h44});
		ahb_write64(10'h08, {8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48,8'h48});
		ahb_write64(10'h08, {8'h4A,8'h4A,8'h4A,8'h4A,8'h4A,8'h4A,8'h4A,8'h4A});
		ahb_write64(10'h08, {8'h4C,8'h4C,8'h4C,8'h4C,8'h4C,8'h4C,8'h4C,8'h4C});
		ahb_write64(10'h08, {8'h4E,8'h4E,8'h4E,8'h4E,8'h4E,8'h4E,8'h4E,8'h4E});
		ahb_write64(10'h08, {8'h50,8'h50,8'h50,8'h50,8'h50,8'h50,8'h50,8'h50});
		ahb_write8 (10'h22, 8'h01);
		poll_done();
		all_pass = 1'b1;
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h3838383838383838)
			all_pass = 1'b0;
		$display("out[0]=%h (exp %h)", read_data, 64'h3838383838383838);
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4040404040404040)
			all_pass = 1'b0;
		$display("out[1]=%h (exp %h)", read_data, 64'h4040404040404040);
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4444444444444444)
			all_pass = 1'b0;
		$display("out[2]=%h (exp %h)", read_data, 64'h4444444444444444);
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4848484848484848)
			all_pass = 1'b0;
		$display("out[3]=%h (exp %h)", read_data, 64'h4848484848484848);
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4a4a4a4a4a4a4a4a)
			all_pass = 1'b0;
		$display("out[4]=%h (exp %h)", read_data, 64'h4a4a4a4a4a4a4a4a);
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4c4c4c4c4c4c4c4c)
			all_pass = 1'b0;
		$display("out[5]=%h (exp %h)", read_data, 64'h4c4c4c4c4c4c4c4c);
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h4e4e4e4e4e4e4e4e)
			all_pass = 1'b0;
		$display("out[6]=%h (exp %h)", read_data, 64'h4e4e4e4e4e4e4e4e);
		ahb_read64(10'h18, read_data);
		if (read_data != 64'h5050505050505050)
			all_pass = 1'b0;
		$display("out[7]=%h (exp %h)", read_data, 64'h5050505050505050);
		if (all_pass) begin
			$display("pass"); pass_count++; end
		else begin
			$error("fail");  fail_count++; end

		test_num = 6;
		$display("\ntest %0d: inference latency <= 55 cycles", test_num);
		reset_dut();
		write_identity_weights();
		load_weights();

		ahb_write64(10'h10, 64'h0);
		ahb_write8(10'h24, 8'h02);

		for (i=0; i<8; i++)
			ahb_write64(10'h08, 64'h3838383838383838);

		@(negedge clk);

		ahb_write8(10'h22, 8'h01);

		begin
			integer timeout;
			timeout = 0;
			while (DUT.ctrl.start_inference != 1'b1) begin
				@(posedge clk);
				timeout++;
				if (timeout > 100) begin
					$error("timeout waiting for start_inference");
					break;
				end
			end
		end

		@(posedge clk);
		@(posedge clk);

		cycle_count = 0;
		while (!DUT.ctrl.inference_done) begin
			@(posedge clk);
			cycle_count++;
			if (cycle_count > 300) begin
				$error("inference never completed");
				break;
			end
		end

		$display("inference latency = %0d cycles", cycle_count);

		if (cycle_count <= 55) begin
			$display("pass");
			pass_count++;
		end else begin
			$error("fail: over 55 cycles");
			fail_count++;
		end

		test_num = 7;
		$display("\ntest %0d: back-to-back inference", test_num);
		reset_dut();
		write_identity_weights();
		load_weights();
		ahb_write64(10'h10, 64'h0);
		ahb_write8 (10'h24, 8'h02);

		ahb_write64(10'h08, 64'h3838383838383838);
		ahb_write8(10'h22, 8'h01);
		poll_done();

		//read first output to avoid overrun error
		ahb_read64(10'h18, read_data);
		
		ahb_write64(10'h08, 64'h4040404040404040);
		ahb_write8(10'h22, 8'h01);
		poll_done();

		ahb_read64(10'h18, read_data);

		if (read_data == 64'h4040404040404040) begin
			$display("pass"); pass_count++;
		end else begin
			$error("fail"); fail_count++;
		end

		test_num = 8;
		$display("\ntest %0d: weight reload", test_num);
		reset_dut();

		for (i = 0; i < 8; i++)
			ahb_write64(10'h00,64'h4040404040404040);

		load_weights();
		
		ahb_write64(10'h10, 64'h0);
		ahb_write8(10'h24, 8'h02);

		ahb_write64(10'h08, 64'h3838383838383838);
		ahb_write8(10'h22, 8'h01);
		poll_done();

		ahb_read64(10'h18, read_data);

		if (read_data == 64'h5858585858585858) begin
			$display("pass"); pass_count++; end
		else begin
			$error("fail"); fail_count++; end

		test_num = 9;
		$display("\ntest %0d: status register", test_num);

		reset_dut();
		all_pass = 1'b1;

		write_identity_weights();
		load_weights();
		ahb_write64(10'h10, 64'h0);
		ahb_write8 (10'h24, 8'h02);

		for (i = 0; i < 8; i++)
			ahb_write64(10'h08, 64'h3838383838383838);
		
		ahb_write8(10'h22, 8'h01);

		ahb_read8(10'h23, status_byte);
		if (status_byte[1] != 1'b1)
			all_pass = 1'b0;

		poll_done();

		ahb_read8(10'h23, status_byte);
		if (status_byte[0] != 1'b1)
			all_pass = 1'b0;
		
		if (all_pass) begin
			$display("pass"); pass_count++; end
		else begin
			$error("fail"); fail_count++; end
		
		test_num = 10;
		$display("\ntest %0d:overrun error", test_num);

		reset_dut();
		write_identity_weights();
		load_weights();
		ahb_write64(10'h10, 64'h0);
		ahb_write8 (10'h24, 8'h02);

		ahb_write64(10'h08, 64'h3838383838383838);
		ahb_write8(10'h22, 8'h01);
		poll_done();

		ahb_write64(10'h08, 64'h3838383838383838);
		ahb_write8(10'h22, 8'h01);

		@(posedge clk);

		ahb_read64(10'h20, read_data);

		if (read_data[1]) begin
			$display("pass"); pass_count++;
		end else begin
			$error("fail"); fail_count++;
		end
		
		test_num = 11;
		$display("\ntest %0d:NaN error", test_num);

		reset_dut();
		write_identity_weights();
		load_weights();

		ahb_write64(10'h10, 64'h0);
		ahb_write8(10'h24, 8'h02);

		ahb_write64(10'h08, 64'h7979797979797979);
		ahb_write8(10'h22, 8'h01);

		poll_done();

		ahb_read8(10'h21, status_byte);
		ahb_read64(10'h18, read_data);

		$display("infnan reg = %h, output = %h", status_byte, read_data);

		if (status_byte[0] == 1'b1) begin
			$display("pass");
			pass_count++;
		end else begin
			$error("fail: nan flag not set");
			fail_count++;
		end

		test_num = 12;
		$display("\ntest %0d:Inf error", test_num);

		reset_dut();
		
		for (i=0; i<8; i++)
			ahb_write64(10'h00, 64'h7777777777777777);

		load_weights();

		ahb_write64(10'h10, 64'h0);
		ahb_write8(10'h24, 8'h02);

		ahb_write64(10'h08, 64'h7777777777777777);
		ahb_write8(10'h22, 8'h01);

		poll_done();

		ahb_read8(10'h21, status_byte);
		ahb_read64(10'h18, read_data);

		$display("infnan reg = %h, output = %h", status_byte, read_data);

		if (status_byte[1] == 1'b1) begin
			$display("pass");
			pass_count++;
		end else begin
			$error("fail: inf flag not set");
			fail_count++;
		end
		
		test_num = 13;
		$display("\ntest %0d:RAW Hazard", test_num);

		reset_dut();
		all_pass = 1'b1;

		ahb_write64(10'h10, 64'hCAFE1234CAFE1234);
		ahb_write64(10'h10, 64'hDECAFBADDECAFBED);
		ahb_read64(10'h10, read_data);

		$display("bias after back-to-back writes = %h", read_data);

		if (read_data != 64'hDECAFBADDECAFBED)
			all_pass = 1'b0;
		
		//byte write then 64-bit read
		ahb_write64(10'h10, 64'h0102030405060708);
		@(posedge clk);
		ahb_write8(10'h10, 8'hAA);
		ahb_read64(10'h10, read_data);

		$display("bias after byte write = %h", read_data);

		if (read_data != 64'h01020304050607AA)
			all_pass = 1'b0;

		if (all_pass) begin
			$display("pass"); pass_count++; end
		else begin
			$error("fail"); fail_count++; end

		test_num = 14;
		$display("\ntest %0d: busy_blocked", test_num);

		reset_dut();
		write_identity_weights();
		load_weights();

		ahb_write64(10'h10, 64'h0);
		ahb_write8(10'h24, 8'h02);

		ahb_write64(10'h08, 64'h3838383838383838);
		ahb_write8(10'h22, 8'h01);

		ahb_write_raw_err(10'h08, 64'hCAFECAFECAFECAFE, 3'd3);
		ahb_read64(10'h20, read_data);

		if (read_data[3] == 1'b1) begin
			$display("pass");
			pass_count++;
		end else begin
			$error("fail: busy_blocked bit not set");
			fail_count++;
		end

		poll_done();

		$finish;
	end
endmodule

/* verilator coverage_on */
