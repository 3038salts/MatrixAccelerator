`timescale 1ns / 10ps

module ahb_subordinate_accel (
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
    input logic overrun_err,
    input logic output_ready,
    input logic [1:0] infnan,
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
    output logic weight_written,
    output logic input_written,
    output logic output_read
);

    
    logic [9:0] next_addr_reg, addr_reg;
    logic [1:0] next_size_reg, size_reg;
    logic next_write_reg, write_reg;
    logic next_valid_reg, valid_reg;
    logic error_pending_reg, next_error_pending_reg;

    logic [7:0] regs [0:36];
    logic [7:0] next_regs [0:36];

    logic [63:0] hrdata_reg, next_hrdata;

    // logic nan_flag, inf_flag, next_nan_reg, next_inf_reg;

    // assign nan_flag = infnan[0];
    // assign inf_flag = infnan[1];
    
    // always_ff @(posedge clk, negedge n_rst) begin
    //     if (~n_rst)
    //         {regs[10'h21][1], regs[10'h21][0]} <= 2'b0;
    //     else
    //         {regs[10'h21][1], regs[10'h21][0]} <= {next_inf_reg, next_nan_reg};
    // end

    logic read;
    logic write;
    logic access_error;
    logic align_error;
    logic busy_blocked;
    logic burst_error;
    logic current_error;

    logic [7:0] write_byte0, write_byte1, write_byte2, write_byte3;
    
    logic [3:0] burst_beat_bytes; //size of ongoing burst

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

    typedef enum logic [1:0] {
        IDLE, ERR1
    } err_state_t;

    err_state_t err_state, next_err_state;

    //if inf or nan high dont make it go low until start_inference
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

            error_pending_reg <= 1'b0;
            err_state <= IDLE;

            for (int i = 0; i < 37; i++) begin
                regs[i] <= 0;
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

            error_pending_reg <= next_error_pending_reg;
            err_state <= next_err_state;

            for (int i = 0; i < 37; i++) begin
                regs[i] <= next_regs[i];
            end
        end
    end

    assign hrdata = hrdata_reg;

    assign weight_val = {regs[7], regs[6], regs[5], regs[4], regs[3], regs[2], regs[1], regs[0]};
    assign input_val = {regs[15], regs[14], regs[13], regs[12], regs[11], regs[10], regs[9], regs[8]};
    assign bias_val = {regs[23], regs[22], regs[21], regs[20], regs[19], regs[18], regs[17], regs[16]};

    assign activation_mode = regs[36][1:0];
    assign start_inference = regs[34][0] && !inference_done;
    assign load_weights = regs[34][1] && !weights_done;

    assign weight_written = valid_reg && write_reg && (addr_reg >= 10'h0) && (addr_reg <= 10'h7);
    assign input_written = valid_reg && write_reg && (addr_reg >= 10'h8) && (addr_reg <= 10'hF);
    assign output_read = valid_reg && !write_reg && (addr_reg >= 10'h18) && (addr_reg <= 10'h1F);

    always_comb begin
        case (burst_size_reg)
            2'd0: burst_beat_bytes = 4'd1;
            2'd1: burst_beat_bytes = 4'd2;
            2'd2: burst_beat_bytes = 4'd4;
            default: burst_beat_bytes = 4'd8;
        endcase
    end

    //Align error
    always_comb begin
        case (hsize)
            2'd0: align_error = 1'b0;
            2'd1: align_error = haddr[0];
            2'd2: align_error = (haddr[1:0] != 2'b0);
            2'd3: align_error = (haddr[2:0] != 3'b0);
            default: align_error = 1'b1;
        endcase
    end

    //Access error
    logic illegal_addr, ro_violation, wo_violation, size_range_error;

    always_comb begin
        access_error = 1'b0;

        read = hsel && ((htrans == 2'b10) || (htrans == 2'b11)) && ~hwrite;
        write = hsel && ((htrans == 2'b10) || (htrans == 2'b11)) && hwrite;
        illegal_addr = 1'b0;
        ro_violation = 1'b0;
        wo_violation = 1'b0;
        size_range_error = 1'b0;
        busy_blocked = 1'b0;
        access_error = 1'b0;

        if (!(haddr <= 10'h24))
            illegal_addr = 1'b1;

        if (write) begin
            if ((haddr >= 10'h18 && haddr <= 10'h1F) || (haddr >= 10'h20 && haddr <= 10'h21) || (haddr == 10'h23)) begin
                ro_violation = 1'b1;
            end
            if ((haddr == 10'h22) || (haddr == 10'h24)) begin
                if (hsize != 2'd0)
                    size_range_error = 1'b1;
            end
        end
        
        if (read) begin
            if ((haddr <= 10'h07) || (haddr >= 10'h08 && haddr <= 10'h0F)) begin
                wo_violation = 1'b1;
            end
        end

        //bias register region size limit check
        if ((read || write) && ((haddr >= 10'h10) && (haddr <= 10'h17))) begin
            case (hsize)
                2'd0: size_range_error = 1'b0;
                2'd1: if (haddr > 10'h16) begin
                        size_range_error = 1'b1;
                end
                2'd2: if (haddr > 10'h14) begin
                        size_range_error = 1'b1;
                end
                2'd3: if (haddr > 10'h10) begin
                            size_range_error = 1'b1;
                end
                default: size_range_error = 1'b1;
            endcase
        end

        if ((busy) && (read || write)) begin
            if ((haddr <= 10'h0F) || (haddr >= 10'h18 && haddr <= 10'h1F))
                busy_blocked = 1'b1;
        end

        access_error = illegal_addr | ro_violation | wo_violation | size_range_error;
        
    end

    always_comb begin
        wrap_size = 10'd0; //using registered size!

        case (burst_type_reg)
            3'd2, 3'd3: wrap_size = {6'd0, burst_beat_bytes} * 10'd4;
            3'd4, 3'd5: wrap_size = {6'd0, burst_beat_bytes} * 10'd8;
            3'd6, 3'd7: wrap_size = {6'd0, burst_beat_bytes} * 10'd16;
            default: wrap_size = {6'd0, burst_beat_bytes};
        endcase
    end

    //next seq beat address
    always_comb begin
        next_addr_calc = burst_last_addr_reg + {6'd0, burst_beat_bytes};
        wrap_start = burst_last_addr_reg & ~(wrap_size - 10'd1);
        expected_addr = next_addr_calc;

        if ((burst_type_reg == 3'd2) || (burst_type_reg == 3'd4) || (burst_type_reg == 3'd6)) begin
            if (next_addr_calc >= (wrap_start + wrap_size))
                expected_addr = wrap_start;
            else
                expected_addr = next_addr_calc;
        end
    end

    always_comb begin
        burst_error = 1'b0;
        if (hsel && (htrans == 2'b11)) begin
            if (!burst_active)
                burst_error = 1'b1;
            else if (hwrite != burst_write_reg)
                burst_error = 1'b1;
            else if (hsize != burst_size_reg)
                burst_error = 1'b1;
            else if (haddr != expected_addr)
                burst_error = 1'b1;
            else if ((burst_count_reg == 5'd0) && (burst_type_reg != 3'd1))
                burst_error = 1'b1;
        end
    end

    //two-cycle error response
    always_comb begin
        hresp = 1'b0;
        hready = 1'b1;
        next_err_state = err_state;

        case (err_state)
            IDLE: begin
                if (error_pending_reg) begin
                    hresp = 1'b1;
                    hready = 1'b0;
                    next_err_state = ERR1;
                end else begin
                    hresp = 1'b0;
                    hready = 1'b1;
                    next_err_state = IDLE;
                end
            end
            ERR1: begin
                hresp = 1'b1;
                hready = 1'b1;
                next_err_state = IDLE;
            end
            default: begin
                hresp = 1'b0;
                hready = 1'b1;
                next_err_state = IDLE;
            end
        endcase
    end

    always_comb begin
        next_addr_reg = addr_reg;
        next_size_reg = size_reg;
        next_write_reg = write_reg;
        next_valid_reg = 1'b0;
        next_error_pending_reg = 1'b0;

        next_hrdata = hrdata_reg;

        next_burst_active = burst_active;
        next_burst_type_reg = burst_type_reg;
        next_burst_last_addr_reg = burst_last_addr_reg;
        next_burst_size_reg = burst_size_reg;
        next_burst_write_reg = burst_write_reg;
        next_burst_count_reg = burst_count_reg;

        case (addr_reg[2:0])
            3'd0: begin
                write_byte0 = hwdata[7:0];
                write_byte1 = hwdata[15:8];
                write_byte2 = hwdata[23:16];
                write_byte3 = hwdata[31:24];
            end
            3'd1: begin
                write_byte0 = hwdata[15:8];
                write_byte1 = hwdata[23:16];
                write_byte2 = hwdata[31:24];
                write_byte3 = hwdata[39:32];
            end
            3'd2: begin
                write_byte0 = hwdata[23:16];
                write_byte1 = hwdata[31:24];
                write_byte2 = hwdata[39:32];
                write_byte3 = hwdata[47:40];
            end
            3'd3: begin
                write_byte0 = hwdata[31:24];
                write_byte1 = hwdata[39:32];
                write_byte2 = hwdata[47:40];
                write_byte3 = hwdata[55:48];
            end
            3'd4: begin
                write_byte0 = hwdata[39:32];
                write_byte1 = hwdata[47:40];
                write_byte2 = hwdata[55:48];
                write_byte3 = hwdata[63:56];
            end
            3'd5: begin
                write_byte0 = hwdata[47:40];
                write_byte1 = hwdata[55:48];
                write_byte2 = hwdata[63:56];
                write_byte3 = 8'h00;
            end
            3'd6: begin
                write_byte0 = hwdata[55:48];
                write_byte1 = hwdata[63:56];
                write_byte2 = 8'h00;
                write_byte3 = 8'h00;
            end
            3'd7: begin
                write_byte0 = hwdata[63:56];
                write_byte1 = 8'h00;
                write_byte2 = 8'h00;
                write_byte3 = 8'h00;
            end
        endcase
                

        for (int i = 0; i < 37; i++) begin
            next_regs[i] = regs[i];
        end

        next_regs[24] = accel_output[7:0];
        next_regs[25] = accel_output[15:8];
        next_regs[26] = accel_output[23:16];
        next_regs[27] = accel_output[31:24];
        next_regs[28] = accel_output[39:32];
        next_regs[29] = accel_output[47:40];
        next_regs[30] = accel_output[55:48];
        next_regs[31] = accel_output[63:56];
        
        if (inference_done) begin
            next_regs[34][0] = 1'b0;
        end
        
        if (weights_done)
            next_regs[34][1] = 1'b0;

        if ((err_state == IDLE) && hsel && ((htrans == 2'b10) || (htrans == 2'b11)) && (access_error || align_error || busy_blocked || burst_error)) begin
            next_error_pending_reg = 1'b1;
        end

        if ((err_state == IDLE) && !error_pending_reg && hsel && ((htrans == 2'b10) || (htrans == 2'b11)) && !(access_error || align_error || busy_blocked || burst_error)) begin
            next_addr_reg = haddr;
            next_size_reg = hsize;
            next_write_reg = hwrite;
            next_valid_reg = 1'b1;

            if (htrans == 2'b10) begin
                if (hburst == 3'd0) begin
                    next_burst_active = 1'b0;
                    next_burst_count_reg = 5'd0;
                end else begin
                    next_burst_active = 1'b1;
                    next_burst_type_reg = hburst;
                    next_burst_last_addr_reg = haddr;
                    next_burst_size_reg = hsize;
                    next_burst_write_reg = hwrite;
                    case (hburst)
                        3'd1: next_burst_count_reg = 5'd0;
                        3'd2, 3'd3: next_burst_count_reg = 5'd3;
                        3'd4, 3'd5: next_burst_count_reg = 5'd7;
                        3'd6, 3'd7: next_burst_count_reg = 5'd15;
                        default: next_burst_count_reg = 5'd0;
                    endcase
                end
            
            end else if (htrans == 2'b11) begin
                next_burst_last_addr_reg = haddr;
                if (burst_type_reg != 3'd1 && burst_count_reg > 5'd0)
                    next_burst_count_reg = burst_count_reg - 5'd1;
                if (burst_count_reg == 5'd1 && burst_type_reg != 3'd1)
                    next_burst_active = 1'b0;

            end else begin
                next_burst_active = 1'b0;
            end        
        end

        //Clear on read
        if (valid_reg && !write_reg) begin
            if (addr_reg == 10'h20)
                next_regs[32] = 8'h0;
            if (addr_reg == 10'h21)
                next_regs[33] = 8'h0;
        end
        
        if (valid_reg && write_reg) begin
            //Weight register (0x00 to 0x07)
            if (addr_reg <= 10'h7) begin
                next_regs[0] = 0;
                next_regs[1] = 0;
                next_regs[2] = 0;
                next_regs[3] = 0;
                next_regs[4] = 0;
                next_regs[5] = 0;
                next_regs[6] = 0;
                next_regs[7] = 0;

                case (size_reg)
                    2'd0: next_regs[addr_reg[5:0]] = write_byte0;

                    2'd1: begin
                        next_regs[addr_reg[5:0]] = write_byte0;
                        next_regs[addr_reg[5:0] + 1] = write_byte1;
                    end

                    2'd2: begin
                        next_regs[addr_reg[5:0]] = write_byte0;
                        next_regs[addr_reg[5:0] + 1] = write_byte1;
                        next_regs[addr_reg[5:0] + 2] = write_byte2;
                        next_regs[addr_reg[5:0] + 3] = write_byte3;
                    end

                    2'd3: begin
                        next_regs[0] = hwdata[7:0];
                        next_regs[1] = hwdata[15:8];
                        next_regs[2] = hwdata[23:16];
                        next_regs[3] = hwdata[31:24];
                        next_regs[4] = hwdata[39:32];
                        next_regs[5] = hwdata[47:40];
                        next_regs[6] = hwdata[55:48];
                        next_regs[7] = hwdata[63:56];
                    end

                    default: begin end
                endcase
            end

            //Input register (0x08 to 0x0F)
            else if ((addr_reg >= 10'h8) && (addr_reg <= 10'hF)) begin
                next_regs[8] = 8'h0;
                next_regs[9] = 8'h0;
                next_regs[10] = 8'h0;
                next_regs[11] = 8'h0;
                next_regs[12] = 8'h0;
                next_regs[13] = 8'h0;
                next_regs[14] = 8'h0;
                next_regs[15] = 8'h0;

                case (size_reg)
                    2'd0: next_regs[addr_reg[5:0]] = write_byte0;

                    2'd1: begin
                        next_regs[addr_reg[5:0]] = write_byte0;
                        next_regs[addr_reg[5:0] + 1] = write_byte1;
                    end

                    2'd2: begin
                        next_regs[addr_reg[5:0]] = write_byte0;
                        next_regs[addr_reg[5:0] + 1] = write_byte1;
                        next_regs[addr_reg[5:0] + 2] = write_byte2;
                        next_regs[addr_reg[5:0] + 3] = write_byte3;
                    end

                    2'd3: begin
                        next_regs[8] = hwdata[7:0];
                        next_regs[9] = hwdata[15:8];
                        next_regs[10] = hwdata[23:16];
                        next_regs[11] = hwdata[31:24];
                        next_regs[12] = hwdata[39:32];
                        next_regs[13] = hwdata[47:40];
                        next_regs[14] = hwdata[55:48];
                        next_regs[15] = hwdata[63:56];
                    end

                    default: begin end
                endcase
            end

            //Bias register (0x10 to 0x17)
            else if ((addr_reg >= 10'h10) && (addr_reg <= 10'h17)) begin
                case (size_reg)
                    2'd0: next_regs[addr_reg[5:0]] = write_byte0;

                    2'd1: begin
                        next_regs[addr_reg[5:0]] = write_byte0;
                        next_regs[addr_reg[5:0] + 1] = write_byte1;
                    end

                    2'd2: begin
                        next_regs[addr_reg[5:0]] = write_byte0;
                        next_regs[addr_reg[5:0] + 1] = write_byte1;
                        next_regs[addr_reg[5:0] + 2] = write_byte2;
                        next_regs[addr_reg[5:0] + 3] = write_byte3;
                    end

                    2'd3: begin
                        next_regs[addr_reg[5:0]] = hwdata[7:0];
                        next_regs[addr_reg[5:0] + 1] = hwdata[15:8];
                        next_regs[addr_reg[5:0] + 2] = hwdata[23:16];
                        next_regs[addr_reg[5:0] + 3] = hwdata[31:24];
                        next_regs[addr_reg[5:0] + 4] = hwdata[39:32];
                        next_regs[addr_reg[5:0] + 5] = hwdata[47:40];
                        next_regs[addr_reg[5:0] + 6] = hwdata[55:48];
                        next_regs[addr_reg[5:0] + 7] = hwdata[63:56];
                    end

                    default: begin end
                endcase
            end

            //Control register
            else if (addr_reg == 10'h22) begin
                next_regs[34][1] = write_byte0[1];
                next_regs[34][0] = 1'b0;
                next_regs[34][7:2] = 6'b0;
                if (write_byte0[0]) begin
                    next_regs[34][0] = 1'b1;
                end
            end

            else if (addr_reg == 10'h24) begin
                next_regs[36][1:0] = write_byte0[1:0];
                next_regs[36][7:2] = 6'b0;
            end
        end

        if (read && !(access_error || align_error || busy_blocked || burst_error)) begin
            next_hrdata = 64'd0;

            //Bias
            if ((haddr >= 10'h10) && (haddr <= 10'h17)) begin
                case (hsize)
                    2'd0: begin
                        case (haddr[2:0])
                            3'd0: next_hrdata = {56'd0, regs[haddr[5:0]]};
                            3'd1: next_hrdata = {48'd0, regs[haddr[5:0]], 8'd0};
                            3'd2: next_hrdata = {40'd0, regs[haddr[5:0]], 16'd0};
                            3'd3: next_hrdata = {32'd0, regs[haddr[5:0]], 24'd0};
                            3'd4: next_hrdata = {24'd0, regs[haddr[5:0]], 32'd0};
                            3'd5: next_hrdata = {16'd0, regs[haddr[5:0]], 40'd0};
                            3'd6: next_hrdata = {8'd0, regs[haddr[5:0]], 48'd0};
                            3'd7: next_hrdata = {regs[haddr[5:0]], 56'd0};
                            default: next_hrdata = 64'h0;
                        endcase
                    end

                    2'd1: begin
                        case (haddr[2:0])
                            3'd0: next_hrdata = {48'd0, regs[haddr[5:0] + 1], regs[haddr[5:0]]};
                            3'd2: next_hrdata = {32'd0, regs[haddr[5:0] + 1], regs[haddr[5:0]], 16'd0};
                            3'd4: next_hrdata = {16'd0, regs[haddr[5:0] + 1], regs[haddr[5:0]], 32'd0};
                            3'd6: next_hrdata = {regs[haddr[5:0] + 1], regs[haddr[5:0]], 48'd0};
                            default: next_hrdata = 64'h0;
                        endcase
                    end
                    
                    2'd2: begin
                       case (haddr[2:0])
                            3'd0: next_hrdata = {32'd0, regs[haddr[5:0] + 3], regs[haddr[5:0]+2],regs[haddr[5:0]+1], regs[haddr[5:0]]};
                            3'd4: next_hrdata = {regs[haddr[5:0] + 3], regs[haddr[5:0]+2], regs[haddr[5:0] + 1], regs[haddr[5:0]], 32'd0};
                            default: next_hrdata = 64'h0;
                        endcase
                    end

                    2'd3: begin
                        next_hrdata = {regs[haddr[5:0] + 7], regs[haddr[5:0] + 6], regs[haddr[5:0] + 5],
                                       regs[haddr[5:0] + 4], regs[haddr[5:0] + 3], regs[haddr[5:0] + 2],
                                       regs[haddr[5:0] + 1], regs[haddr[5:0]]};
                    end

                    default: begin
                        next_hrdata = 64'h0;
                    end
                endcase
            end
            //Output register
            else if ((haddr >= 10'h18) && (haddr <= 10'h01F)) begin
                next_hrdata = {regs[31], regs[30], regs[29], regs[28],
                               regs[27], regs[26], regs[25], regs[24]};
            end

            //Error register low byte
            else if (haddr == 10'h20) begin
                case (haddr[2:0])
                    3'd0: next_hrdata = {56'd0, regs[32]};
                    3'd1: next_hrdata = {48'd0, regs[32], 8'd0};
                    3'd2: next_hrdata = {40'd0, regs[32], 16'd0};
                    3'd3: next_hrdata = {32'd0, regs[32], 24'd0};
                    3'd4: next_hrdata = {24'd0, regs[32], 32'd0};
                    3'd5: next_hrdata = {16'd0, regs[32], 40'd0};
                    3'd6: next_hrdata = {8'd0, regs[32], 48'd0};
                    3'd7: next_hrdata = {regs[32], 56'd0};
                    default: next_hrdata = 64'h0;
                endcase
            end
            //Error register high byte
            else if (haddr == 10'h21) begin
                case (haddr[2:0])
                    3'd0: next_hrdata = {56'd0, regs[33]};
                    3'd1: next_hrdata = {48'd0, regs[33], 8'd0};
                    3'd2: next_hrdata = {40'd0, regs[33], 16'd0};
                    3'd3: next_hrdata = {32'd0, regs[33], 24'd0};
                    3'd4: next_hrdata = {24'd0, regs[33], 32'd0};
                    3'd5: next_hrdata = {16'd0, regs[33], 40'd0};
                    3'd6: next_hrdata = {8'd0, regs[33], 48'd0};
                    3'd7: next_hrdata = {regs[33], 56'd0};
                    default: next_hrdata = 64'h0;
                endcase
            end

            //Control register 
            else if (haddr == 10'h22) begin
                case (haddr[2:0])
                    3'd0: next_hrdata = {56'd0, regs[34]};
                    3'd1: next_hrdata = {48'd0, regs[34], 8'd0};
                    3'd2: next_hrdata = {40'd0, regs[34], 16'd0};
                    3'd3: next_hrdata = {32'd0, regs[34], 24'd0};
                    3'd4: next_hrdata = {24'd0, regs[34], 32'd0};
                    3'd5: next_hrdata = {16'd0, regs[34], 40'd0};
                    3'd6: next_hrdata = {8'd0, regs[34], 48'd0};
                    3'd7: next_hrdata = {regs[34], 56'd0};
                    default: next_hrdata = 64'h0;
                endcase
            end

            //Status register 
            else if (haddr == 10'h23) begin
                case (haddr[2:0])
                    3'd0: next_hrdata = {56'd0, {6'd0, busy, output_ready}};
                    3'd1: next_hrdata = {48'd0, {6'd0, busy, output_ready}, 8'd0};
                    3'd2: next_hrdata = {40'd0, {6'd0, busy, output_ready}, 16'd0};
                    3'd3: next_hrdata = {32'd0, {6'd0, busy, output_ready}, 24'd0};
                    3'd4: next_hrdata = {24'd0, {6'd0, busy, output_ready}, 32'd0};
                    3'd5: next_hrdata = {16'd0, {6'd0, busy, output_ready}, 40'd0};
                    3'd6: next_hrdata = {8'd0, {6'd0, busy, output_ready}, 48'd0};
                    3'd7: next_hrdata = {{6'd0, busy, output_ready}, 56'd0};
                    default: next_hrdata = 64'h0;
                endcase
            end

            //Activation register
            else if (haddr == 10'h24) begin
                case (haddr[2:0])
                    3'd0: next_hrdata = {56'd0, regs[36]};
                    3'd1: next_hrdata = {48'd0, regs[36], 8'd0};
                    3'd2: next_hrdata = {40'd0, regs[36], 16'd0};
                    3'd3: next_hrdata = {32'd0, regs[36], 24'd0};
                    3'd4: next_hrdata = {24'd0, regs[36], 32'd0};
                    3'd5: next_hrdata = {16'd0, regs[36], 40'd0};
                    3'd6: next_hrdata = {8'd0, regs[36], 48'd0};
                    3'd7: next_hrdata = {regs[36], 56'd0};
                    default: next_hrdata = 64'h0;
                endcase
            end
        end

        //Raw Hazard
        if ((valid_reg & write_reg) && hsel && htrans[1] && ~hwrite & ~hresp) begin
            //Weight register, full-size access
            if ((addr_reg <= 10'h7) && (haddr <= 10'h7)) begin
                next_hrdata = 64'd0;
                case (size_reg)
                    2'd0: begin
                        case (addr_reg)
                            10'h0: next_hrdata[7:0] = hwdata[7:0];
                            10'h1: next_hrdata[15:8] = hwdata[7:0];
                            10'h2: next_hrdata[23:16] = hwdata[7:0];
                            10'h3: next_hrdata[31:24] = hwdata[7:0];
                            10'h4: next_hrdata[39:32] = hwdata[7:0];
                            10'h5: next_hrdata[47:40] = hwdata[7:0];
                            10'h6: next_hrdata[55:48] = hwdata[7:0];
                            10'h7: next_hrdata[63:56] = hwdata[7:0];
                            default: next_hrdata = 64'd0;
                        endcase 
                    end

                    2'd1: begin
                        case (addr_reg)
                            10'h0: begin
                                next_hrdata[7:0] = hwdata[7:0];
                                next_hrdata[15:8] = hwdata[15:8];
                            end
                            10'h2: begin
                                next_hrdata[23:16] = hwdata[7:0];
                                next_hrdata[31:24] = hwdata[15:8];
                            end
                            10'h4: begin
                                next_hrdata[39:32] = hwdata[7:0];
                                next_hrdata[47:40] = hwdata[15:8];
                            end
                            10'h6: begin
                                next_hrdata[55:48] = hwdata[7:0];
                                next_hrdata[63:56] = hwdata[15:8];
                            end
                            default: next_hrdata = 64'd0;
                        endcase
                    end

                    2'd2: begin
                        case (addr_reg)
                            10'h0: begin
                                next_hrdata[7:0] = hwdata[7:0];
                                next_hrdata[15:8] = hwdata[15:8];
                                next_hrdata[23:16] = hwdata[23:16];
                                next_hrdata[31:24] = hwdata[31:24];
                            end
                            10'h4: begin
                                next_hrdata[39:32] = hwdata[7:0];
                                next_hrdata[47:40] = hwdata[15:8];
                                next_hrdata[55:48] = hwdata[23:16];
                                next_hrdata[63:56] = hwdata[31:24];
                            end
                            default: next_hrdata = 64'd0;
                        endcase
                    end

                    2'd3: begin
                        next_hrdata = hwdata;
                    end

                    default: next_hrdata = 64'd0;
                endcase
            end

            //Input register, full-size access
            else if ((addr_reg >= 10'h8) && (addr_reg <= 10'hF) && (haddr >= 10'h8) && (haddr <= 10'hF)) begin
                next_hrdata = 64'd0;
                case (size_reg)
                    2'd0: begin
                        case (addr_reg)
                            10'h8: next_hrdata[7:0] = hwdata[7:0];
                            10'h9: next_hrdata[15:8] = hwdata[7:0];
                            10'hA: next_hrdata[23:16] = hwdata[7:0];
                            10'hB: next_hrdata[31:24] = hwdata[7:0];
                            10'hC: next_hrdata[39:32] = hwdata[7:0];
                            10'hD: next_hrdata[47:40] = hwdata[7:0];
                            10'hE: next_hrdata[55:48] = hwdata[7:0];
                            10'hF: next_hrdata[63:56] = hwdata[7:0];
                            default: next_hrdata = 64'd0;
                        endcase 
                    end

                    2'd1: begin
                        case (addr_reg)
                            10'h8: begin
                                next_hrdata[7:0] = hwdata[7:0];
                                next_hrdata[15:8] = hwdata[15:8];
                            end
                            10'hA: begin
                                next_hrdata[23:16] = hwdata[7:0];
                                next_hrdata[31:24] = hwdata[15:8];
                            end
                            10'hC: begin
                                next_hrdata[39:32] = hwdata[7:0];
                                next_hrdata[47:40] = hwdata[15:8];
                            end
                            10'hE: begin
                                next_hrdata[55:48] = hwdata[7:0];
                                next_hrdata[63:56] = hwdata[15:8];
                            end
                            default: next_hrdata = 64'd0;
                        endcase
                    end

                    2'd2: begin
                        case (addr_reg)
                            10'h8: begin
                                next_hrdata[7:0] = hwdata[7:0];
                                next_hrdata[15:8] = hwdata[15:8];
                                next_hrdata[23:16] = hwdata[23:16];
                                next_hrdata[31:24] = hwdata[31:24];
                            end
                            10'hC: begin
                                next_hrdata[39:32] = hwdata[7:0];
                                next_hrdata[47:40] = hwdata[15:8];
                                next_hrdata[55:48] = hwdata[23:16];
                                next_hrdata[63:56] = hwdata[31:24];
                            end
                            default: next_hrdata = 64'd0;
                        endcase
                    end

                    2'd3: begin
                        next_hrdata = hwdata;
                    end

                    default: next_hrdata = 64'd0;
                endcase
            end


            //Bias register
            else if ((addr_reg >= 10'h10) && (addr_reg <= 10'h17) && (haddr >= 10'h10) && (haddr <= 10'h17) && (addr_reg == haddr)) begin
                case (size_reg)
                    2'd0: next_hrdata = {56'd0, hwdata[7:0]};
                    2'd1: begin
                        next_hrdata = {48'd0, hwdata[15:8], hwdata[7:0]};
                    end

                    2'd2: begin
                        next_hrdata = {32'd0, hwdata[31:24], hwdata[23:16], hwdata[15:8], hwdata[7:0]};
                    end

                    2'd3: begin
                        next_hrdata = hwdata;
                    end

                    default: next_hrdata = 64'd0;
                endcase
            end
        end

        if (buffer_occ_err)
            next_regs[32][0] = 1'b1;
        if (overrun_err)
            next_regs[32][1] = 1'b1;
        // if (nan_flag)
        //     next_regs[33][0] = 1'b1;
        // if (inf_flag)
        //     next_regs[33][1] = 1'b1;


        if (regs[10'h22][0]) // if inference just started
            next_regs[10'h21][1:0] = 2'b00; // reset to 0
        else begin
            // if inference is complete or otherwise
            next_regs[10'h21][1:0] = regs[10'h21][1:0]; // retain errors 
            if (~regs[10'h23][0] && regs[10'h21][1] == 1'b0) // if inference not complete and inf is low
                next_regs[10'h21][1] = infnan[1]; // keep intaking inf signal
            if (~regs[10'h23][0] && regs[10'h21][0] == 1'b0) // if inference not complete and nan is low
                next_regs[10'h21][0] = infnan[0]; // keep intaking nan signal
        end




        if (busy_blocked && (read || write)) 
            next_regs[32][3] = 1'b1;
    end

endmodule

