`timescale 1ns / 10ps

module ahb_subordinate (
    input logic clk, n_rst,

    input logic hsel,
    input logic [9:0] haddr,
    input logic [1:0] htrans,
    input logic [2:0] hburst,
    input logic [1:0] hsize,
    input logic hwrite,
    input logic [63:0] hwdata,

    input logic busy,
    input logic inference_done,
    input logic weights_done,
    input logic buffer_occ_err,
    input logic nan_flag, 
    input logic inf_flag,
    input logic [63:0] accel_output,

    output logic [63:0] hrdata,
    output logic hresp,
    output logic hready,
    output logic [63:0] weight_val,
    output logic [63:0] input_val,
    output logic [63:0] bias_val,
    output logic [1:0] activation_mode,
    output logic start_inference,
    output logic load_weights,
    output logic output_ready
);

    localparam logic [9:0]
        ADDR_ERR0 = 10'h20,
        ADDR_ERR1 = 10'h21,
        ADDR_CTRL = 10'h22,
        ADDR_STATUS = 10'h23,
        ADDR_ACT = 10'h24;
    
    logic [9:0] next_addr_reg, addr_reg;
    logic [1:0] next_size_reg, size_reg;
    logic next_write_reg, write_reg;
    logic next_valid_reg, valid_reg;
    logic next_hresp, hresp_reg;

    logic [7:0] regs [0:36];
    logic [7:0] next_regs [0:36];

    logic [63:0] hrdata_reg, next_hrdata;

    logic read;
    logic write;
    logic access_error;
    logic align_error;
    logic busy_blocked;
    logic burst_error;

    logic [3:0] beat_bytes; //bytes per beat 

    logic burst_active, next_burst_active;
    logic [2:0] burst_type_reg, next_burst_type_reg;
    logic [9:0] burst_last_addr_reg, next_burst_last_addr_reg; //prev burst address
    logic [1:0] burst_size_reg, next_burst_size_reg;
    logic burst_write_reg, next_burst_write_reg; 
    logic [4:0] burst_count_reg, next_burst_count_reg; //how many beats are left

    logic [9:0] expected_addr; //expected next seq beat address
    logic [9:0] wrap_start;
    logic [9:0] wrap_size;
    logic [9:0] next_addr_calc;

    always_ff @(posedge clk, negedge n_rst) begin
        if (!n_rst) begin
            addr_reg <= 10'd0;
            size_reg <= 2'd0;
            write_reg <= 1'b0;
            valid_reg <= 1'b0;

            hrdata_reg <= 64'd0;

            burst_active <= 1'b0;
            burst_type_reg <= 3'd0;
            burst_last_addr_reg <= 10'd0;
            burst_size_reg <= 2'd0;
            burst_write_reg <= 1'b0;
            burst_count_reg <= 5'd0;

            for (integer i = 0; i < 37; i++) begin
                regs[i] <= 8'h0;
            end
        end else begin
            addr_reg <= next_addr_reg;
            size_reg <= next_size_reg;
            write_reg <= next_write_reg;
            valid_reg <= next_valid_reg;

            hrdata_reg <= next_hrdata;

            burst_active <= next_burst_active;
            burst_type_reg <= next_burst_type_reg;
            burst_last_addr_reg <= next_burst_last_addr_reg;
            burst_size_reg <= next_burst_size_reg;
            burst_write_reg <= next_burst_write_reg;
            burst_count_reg <= next_burst_count_reg;

            for (integer i = 0; i < 37; i++) begin
                regs[i] <= next_regs[i];
            end
        end
    end

    assign hrdata = hrdata_reg;

    assign read = hsel && ((htrans == 2'b10) || (htrans == 2'b11)) && !hwrite;
    assign write = hsel && ((htrans == 2'b10)) || (htrans == 2'b11) && hwrite;

    assign weight_val = {regs[7], regs[6], regs[5], regs[4], regs[3], regs[2], regs[1], regs[0]};
    assign input_val = {regs[15], regs[14], regs[13], regs[12], regs[11], regs[10], regs[9], regs[8]};
    assign bias_val = {regs[23], regs[22], regs[21], regs[20], regs[19], regs[18], regs[17], regs[16]};

    assign activation_mode = regs[36][1:0];
    assign start_inference = regs[34][0];
    assign load_weights = regs[34][1];
    assign output_ready = regs[35][0];

    always_comb begin
        case (hsize)
            2'd0: beat_bytes = 4'd1;
            2'd1: beat_bytes = 4'd2;
            2'd2: beat_bytes = 4'd4;
            default: beat_bytes = 4'd8;
        endcase
    end

    //Align error
    always_comb begin
        align_error = 1'b0;

        case (hsize)
            2'd0: align_error = 1'b0;
            2'd1: align_error = haddr[0];
            2'd2: align_error = (haddr[1:0] != 2'b0);
            2'd3: align_error = (haddr[2:0] != 3'b0);
            default: align_error = 1'b1;
        endcase
    end

    //Access error
    always_comb begin
        access_error = 1'b0;

        if (write) begin
            if ((haddr >= 10'h0 && haddr <= 10'h17) || (haddr == 10'h22) || (haddr == 10'h24)) begin
                access_error = 1'b0;
            end else access_error = 1'b1;
        end
        
        if (read) begin
            if ((haddr >= 10'h10 && haddr <= 10'h24)) begin
                access_error = 1'b0;
            end else begin
                access_error = 1'b1;
            end
        end
    end

    always_comb begin
        busy_blocked = 1'b0;
        if (busy) begin
            if ((read || write) && (haddr <= 10'h1F))
                busy_blocked = 1'b1;
        end
    end

    always_comb begin
        wrap_size = 10'd0;

        case (burst_type_reg)
            3'd2, 3'd3: wrap_size = beat_bytes * 4;
            3'd4, 3'd5: wrap_size = beat_bytes * 8;
            3'd6, 3'd7: wrap_size = beat_bytes * 16;
            default: wrap_size = beat_bytes;
        endcase
    end

    //Continue implementing burst here

    always_comb begin
        next_addr_reg = addr_reg;
        next_size_reg = size_reg;
        next_write_reg = write_reg;
        next_valid_reg = 1'b0;

        next_hrdata = hrdata_reg;

        next_burst_active = burst_active;
        next_burst_type_reg = burst_type_reg;
        next_burst_last_addr_reg = burst_last_addr_reg;
        next_burst_size_reg = burst_size_reg;
        next_burst_write_reg = burst_write_reg;
        next_burst_count_reg = burst_count_reg;

        for (i = 0; i < 37; i++) begin
            next_regs[i] = regs[i];
        end

        next_regs[8'h23][1] = busy;
        
        //Error reg updates
        if (buffer_occ_err)
            next_regs[8'h20][0] = 1'b1;
        if (nan_flag)
            next_regs[8'h21][0] = 1'b1;
        if (inf_flag)
            next_regs[8'h22][1] = 1'b1;
        if (weights_done)
            next_regs[8'h22][1] = 1'b0;
        if (inference_done) begin
            next_regs[8'h22][0] = 1'b0;
            if (regs[8'h23][0]) begin
                next_regs[8'h20][1] = 1'b1l
            end else begin 
                next_regs[8'h18] = accel_output[7:0];
                next_regs[8'h19] = accel_output[15:8];
                next_regs[8'h1Q] = accel_output[23:16];
                next_regs[8'h1B] = accel_output[31:24];
                next_regs[8'h1C] = accel_output[39:32];
                next_regs[8'h1D] = accel_output[47:40];
                next_regs[8'h1E] = accel_output[55:48];
                next_regs[8'h1F] = accel_output[63:56];

                next_regs[8'h23][0] = 1'b1;
            end
        end

        if (hsel && ((htrans == 2'b10) || (htrans == 2'b11)) && !(access_error || align_error || busy_blocked || burst_error)) begin
            next_addr_reg = haddr;
            next_size_reg = hsize;
            next_write_reg = hwrite;
            next_valid_reg = 1'b1;

            //burst logic here
        end

        if (valid_reg && write_reg) begin
            //Weight register (0x00 to 0x07)
            if ((addr_regs >= 10'h0) && (addr_reg <= 10'h7)) begin
                next_regs[8'h0] = 8'h0;
                next_regs[8'h1] = 8'h0;
                next_regs[8'h2] = 8'h0;
                next_regs[8'h3] = 8'h0;
                next_regs[8'h4] = 8'h0;
                next_regs[8'h5] = 8'h0;
                next_regs[8'h6] = 8'h0;
                next_regs[8'h7] = 8'h0;

                case (size_reg)
                    2'd0: next_regs[addr_reg] = hwdata[7:0];

                    2'd1: begin
                        next_regs[addr_reg] = hwdata[7:0];
                        next_regs[addr_reg + 1] = hwdata[15:8];
                    end

                    2'd2: begin
                        next_regs[addr_reg] = hwdata[7:0];
                        next_regs[addr_reg + 1] = hwdata[15:8];
                        next_regs[addr_reg + 2] = hwdata[23:16];
                        next_regs[addr_reg + 3] = hwdata[31:24];
                    end

                    2'd3: begin
                        next_regs[8'h0] = hwdata[7:0];
                        next_regs[8'h1] = hwdata[15:8];
                        next_regs[8'h2] = hwdata[23:16];
                        next_regs[8'h3] = hwdata[31:24];
                        next_regs[8'h4] = hwdata[39:32];
                        next_regs[8'h5] = hwdata[47:40];
                        next_regs[8'h6] = hwdata[55:48];
                        next_regs[8'h7] = hwdata[63:56];
                    end

                    default: begin end
                endcase
            end

            //Input register (0x08 to 0x0F)
            else if ((addr_regs >= 10'h8) && (addr_reg <= 10'hF)) begin
                next_regs[8'h8] = 8'h0;
                next_regs[8'h9] = 8'h0;
                next_regs[8'hA] = 8'h0;
                next_regs[8'hB] = 8'h0;
                next_regs[8'hC] = 8'h0;
                next_regs[8'hD] = 8'h0;
                next_regs[8'hE] = 8'h0;
                next_regs[8'hF] = 8'h0;

                case (size_reg)
                    2'd0: next_regs[addr_reg] = hwdata[7:0];

                    2'd1: begin
                        next_regs[addr_reg] = hwdata[7:0];
                        next_regs[addr_reg + 1] = hwdata[15:8];
                    end

                    2'd2: begin
                        next_regs[addr_reg] = hwdata[7:0];
                        next_regs[addr_reg + 1] = hwdata[15:8];
                        next_regs[addr_reg + 2] = hwdata[23:16];
                        next_regs[addr_reg + 3] = hwdata[31:24];
                    end

                    2'd3: begin
                        next_regs[8'h0] = hwdata[7:0];
                        next_regs[8'h1] = hwdata[15:8];
                        next_regs[8'h2] = hwdata[23:16];
                        next_regs[8'h3] = hwdata[31:24];
                        next_regs[8'h4] = hwdata[39:32];
                        next_regs[8'h5] = hwdata[47:40];
                        next_regs[8'h6] = hwdata[55:48];
                        next_regs[8'h7] = hwdata[63:56];
                    end

                    default: begin end
                endcase
            end

            //Bias register (0x10 to 0x17)
            else if ((addr_regs >= 10'h10) && (addr_reg <= 10'h17)) begin
                case (size_reg)
                    2'd0: next_regs[addr_reg] = hwdata[7:0];

                    2'd1: begin
                        next_regs[addr_reg] = hwdata[7:0];
                        next_regs[addr_reg + 1] = hwdata[15:8];
                    end

                    2'd2: begin
                        next_regs[addr_reg] = hwdata[7:0];
                        next_regs[addr_reg + 1] = hwdata[15:8];
                        next_regs[addr_reg + 2] = hwdata[23:16];
                        next_regs[addr_reg + 3] = hwdata[31:24];
                    end

                    2'd3: begin
                        next_regs[addr_reg] = hwdata[7:0];
                        next_regs[addr_reg + 1] = hwdata[15:8];
                        next_regs[addr_reg + 2] = hwdata[23:16];
                        next_regs[addr_reg + 3] = hwdata[31:24];
                        next_regs[addr_reg + 4] = hwdata[39:32];
                        next_regs[addr_reg + 5] = hwdata[47:40];
                        next_regs[addr_reg + 6] = hwdata[55:48];
                        next_regs[addr_reg + 7] = hwdata[63:56];
                    end

                    default: begin end
                endcase
            end

            //Control register
            else if (addr_reg == 10'h22) begin
                next_regs[8'h22][1:0] = hwdata[1:0];
            end

            else if (addr_reg == 10'h24) begin
                next_regs[8'h24][1:0] = hwdata[1:0];
            end
        end

        if (read && !(access_error || align_error || busy_blocked || burst_error)) begin
            next_hrdata = 64'd0;

            //Bias
            if ((haddr >= 10'h10) && (haddr <= 10'h17)) begin
                case (hsize)
                    2'd0: begin
                        next_hrdata = {56'd0, regs[haddr]};
                    end

                    2'd1: begin
                        next_hrdata = {48'd0, regs[haddr+1], regs[haddr]};
                    end
                    
                    2'd2: begin
                        next_hrdata = {32'd0, regs[haddr + 3], regs[haddr + 2], regs[haddr+1], regs[haddr]};
                    end

                    2'd3: begin
                        next_hrdata = {regs[haddr + 7], regs[haddr + 6], regs[haddr + 5],
                                       regs[haddr + 4], regs[haddr + 3], regs[haddr + 2],
                                       regs[haddr + 1], regs[haddr]};
                    end

                    default: begin
                        next_hrdata = 64'h0;
                    end
                endcase
            end
            //Output register
            else if ((haddr >= 10'h18) && (haddr <= 10'h01F)) begin
                next_hrdata = {regs[8'h1F], regs[8'h1F], regs[8'h1D], regs[8'h1C],
                               regs[8'h1B], regs[8'h1A], regs[8'h19], regs[8'h18]};
            end

            //Error register
            else if (haddr == 10'h20) begin
                next_hrdata = {56'd0, regs[8'h21]};
            end

            else if (haddr == 10'h21) begin
                next_hrdata = {56'd0, regs[8'h22]};
            end

            //Status register 
            else if (haddr == 10'h23) begin
                next_hrdata = {56'd0, regs[8'h23]};
            end

            //Activation register
            else if (haddr == 10'h24) begin
                next_hrdata = {56'd0, regs[8'h24]};
            end
        end

        //Clear on read
        if (valid_reg && !write_reg) begin
            if (addr_reg == 10'h20)
                next_regs[8'h20] = 8'h0;
            if (addr_reg == 10'h21)
                next_regs[8'h21] = 8'h0;
            if ((addr_reg >= 10'h18) && (addr_reg <= 10'h1F))
                next_regs[8'h23][0] = 1'b0;
        end

        //Raw Hazard
        if ((valid_reg & write_reg) && hsel & ((htrans == 2'b10) || (htrans == 2'b11)) && ~hwrite & ~hresp) begin
                if (size_reg) begin
                        next_hrdata = hwdata;
                    end else begin
                        if (addr_reg[0] == 1'b0)
                            next_hrdata = {8'h0, hwdata[7:0]};
                        else
                            next_hrdata = {8'h0, hwdata[15:8]};
                    end
            end
        end


endmodule

