`timescale 1ns / 10ps

module ahb_subordinate (
    input logic clk, n_rst,

    input logic hsel,
    input logic [3:0] haddr,
    input logic [1:0] htrans,
    input logic hsize,
    input logic hwrite,
    input logic [15:0] hwdata,

    input logic [15:0] fir_out,
    input logic error,
    input logic modwait,
    input logic clear_coeff,
    input logic [1:0] coeff_num,

    output logic [15:0] hrdata,
    output logic hresp,
    output logic data_ready,
    output logic [15:0] sample_data,
    output logic [15:0] fir_coefficient,
    output logic new_coeff_set
);

    localparam logic [3:0]
        ADDR_STATUS = 4'h0,
        ADDR_RESULT = 4'h2,
        ADDR_SAMPLE = 4'h4,
        ADDR_F0 = 4'h6,
        ADDR_F1 = 4'h8,
        ADDR_F2 = 4'hA,
        ADDR_F3 = 4'hC,
        ADDR_NEW_COEFF = 4'hE;
    
    logic [3:0] next_addr_reg, addr_reg;
    logic next_size_reg, size_reg;
    logic next_write_reg, write_reg;
    logic next_valid_reg, valid_reg;
    logic next_hresp, hresp_reg;

    logic [15:0] sample_data_reg, next_sample_data_reg;
    logic [15:0] f0_reg, next_f0_reg;
    logic [15:0] f1_reg, next_f1_reg;
    logic [15:0] f2_reg, next_f2_reg;
    logic [15:0] f3_reg, next_f3_reg;
    logic new_coeff_set_reg, next_new_coeff_set_reg;

    logic [15:0] hrdata_reg, next_hrdata;

    //data_ready FSM
    typedef enum logic [1:0] {
        IDLE,
        READY1,
        READY2
    } ready_state_t;

    ready_state_t state, next_state;

    logic load_sample;
    
    logic [15:0] read_data;

    logic [3:0] write_block_addr;
    logic [3:0] read_block_addr;

    always_ff @(posedge clk, negedge n_rst) begin
        if (!n_rst) begin
            addr_reg <= 4'd0;
            size_reg <= 1'b0;
            write_reg <= 1'b0;
            valid_reg <= 1'b0;

            sample_data_reg <= 16'd0;
            f0_reg <= 16'd0;
            f1_reg <= 16'd0;
            f2_reg <= 16'd0;
            f3_reg <= 16'd0;
            new_coeff_set_reg <= 1'b0;

            hrdata_reg <= 16'd0;

            state <= IDLE;
        end else begin
            addr_reg <= next_addr_reg;
            size_reg <= next_size_reg;
            write_reg <= next_write_reg;
            valid_reg <= next_valid_reg;

            sample_data_reg <= next_sample_data_reg;
            f0_reg <= next_f0_reg;
            f1_reg <= next_f1_reg; 
            f2_reg <= next_f2_reg;
            f3_reg <= next_f3_reg;
            new_coeff_set_reg <= next_new_coeff_set_reg;

            hrdata_reg <= next_hrdata;

            state <= next_state;
        end
    end

    assign hrdata = hrdata_reg;
    assign sample_data = sample_data_reg;
    assign new_coeff_set = new_coeff_set_reg;

    assign write_block_addr = {addr_reg[3:1], 1'b0};
    assign read_block_addr = {haddr[3:1], 1'b0};

    always_comb begin
        case (coeff_num)
            2'd0: fir_coefficient = f0_reg;
            2'd1: fir_coefficient = f1_reg;
            2'd2: fir_coefficient = f2_reg;
            2'd3: fir_coefficient = f3_reg;
            default: fir_coefficient = 16'd0;
        endcase
    end

    //hresp
    always_comb begin
        hresp = 1'b0;

        if (hsel && (htrans == 2'b10)) begin
            if (hwrite) begin
            case (haddr)
                4'h4, 4'h5, 4'h6, 4'h7, 4'h8, 4'h9, 
                4'hA, 4'hB, 4'hC, 4'hD, 4'hE: begin
                    hresp = 1'b0;
                end        

                default: hresp = 1'b1;

            endcase
            end else begin
            case (haddr)
                4'hF: begin
                    hresp = 1'b1;
            end 
            default: hresp = 1'b0;
            endcase 
            end        
        end
    end

    //data_ready FSM
    always_comb begin
        data_ready = 1'b0;
        next_state = state;

        case (state)
            IDLE: begin
                data_ready = 1'b0;
                if (load_sample)
                    next_state = READY1;
            end

            READY1: begin
                data_ready = 1'b1;
                next_state = READY2;
            end

            READY2: begin
                data_ready = 1'b1;
                next_state = IDLE;
            end

            default: begin
                data_ready = 1'b0;
                next_state = IDLE;
            end
        endcase
    end

    always_comb begin
        next_addr_reg = addr_reg;
        next_size_reg = size_reg;
        next_write_reg = write_reg;
        next_valid_reg = 1'b0;

        next_sample_data_reg = sample_data_reg;
        next_f0_reg = f0_reg;
        next_f1_reg = f1_reg;
        next_f2_reg = f2_reg;
        next_f3_reg = f3_reg;
        next_new_coeff_set_reg = new_coeff_set_reg;

        next_hrdata = hrdata_reg;

        load_sample = 1'b0;

        if (hsel && (htrans == 2'b10) && !hresp) begin
            next_addr_reg = haddr;
            next_size_reg = hsize;
            next_write_reg = hwrite;
            next_valid_reg = 1'b1;
        end

        if (clear_coeff) begin
            next_new_coeff_set_reg = 1'b0;
        end

        if (valid_reg && write_reg) begin
            case (addr_reg)
            
            ADDR_SAMPLE, ADDR_F0, ADDR_F1, ADDR_F2, ADDR_F3, 4'h5, 4'h7, 4'h9, 4'hB, 4'hD: begin
            if (!size_reg && (addr_reg != ADDR_NEW_COEFF))begin 
            if (addr_reg[0]) begin
                case (write_block_addr)
                    ADDR_SAMPLE: next_sample_data_reg[15:8] = hwdata[15:8];
                    ADDR_F0: next_f0_reg [15:8] = hwdata[15:8];
                    ADDR_F1: next_f1_reg[15:8] = hwdata[15:8];
                    ADDR_F2: next_f2_reg[15:8] = hwdata[15:8];
                    ADDR_F3: next_f3_reg[15:8] = hwdata[15:8];
                    default: begin end
                endcase
            end else begin
                case (write_block_addr)
                    ADDR_SAMPLE: next_sample_data_reg[7:0] = hwdata[7:0];
                    ADDR_F0: next_f0_reg[7:0] = hwdata[7:0];
                    ADDR_F1: next_f1_reg[7:0] = hwdata[7:0];
                    ADDR_F2: next_f2_reg[7:0] = hwdata[7:0];
                    ADDR_F3: next_f3_reg[7:0] = hwdata[7:0];
                default: begin end
            endcase
        end
        end else if (size_reg && !addr_reg[0]) begin
            case (addr_reg)
                ADDR_SAMPLE: begin
                    next_sample_data_reg[7:0] = hwdata[7:0];
                    next_sample_data_reg[15:8] = hwdata[15:8];
                end
                ADDR_F0: begin
                    next_f0_reg [15:8] = hwdata[15:8];
                    next_f0_reg[7:0] = hwdata[7:0];
                end
                ADDR_F1: begin
                    next_f1_reg[15:8] = hwdata[15:8];
                    next_f1_reg[7:0] = hwdata[7:0];
                end
                ADDR_F2: begin 
                    next_f2_reg[15:8] = hwdata[15:8];
                    next_f2_reg[7:0] = hwdata[7:0];
                end
                ADDR_F3: begin
                    next_f3_reg[15:8] = hwdata[15:8];
                    next_f3_reg[7:0] = hwdata[7:0];
                end
                default: begin end
            endcase
        end

        if (write_block_addr == ADDR_SAMPLE)
            load_sample = 1'b1;
        end

        ADDR_NEW_COEFF: begin
            next_new_coeff_set_reg = hwdata[0];
        end

        default: begin end
    endcase
    end

        if (hsel && (htrans == 2'b10) && !hwrite && !hresp) begin
            case (haddr)
                4'h0: begin
                    if (!hsize) begin
                        next_hrdata = {15'h0, (modwait | new_coeff_set_reg)};
                    end else begin
                        next_hrdata = {7'd0, error, 7'd0, (modwait | new_coeff_set_reg)};
                    end
                end

                4'h1: begin
                    next_hrdata = {{7'd0, error}, 8'h0};
                end

                4'h2: begin
                    if (!hsize) begin
                        next_hrdata = {8'h0, fir_out[7:0]};
                    end else begin
                        next_hrdata = fir_out;
                    end
                end

                4'h3: begin
                    next_hrdata = {fir_out[15:8], 8'h0};
                end

                4'h4: begin
                    if (!hsize) begin
                        next_hrdata = {8'h00, sample_data_reg[7:0]};
                    end else begin
                        next_hrdata = sample_data_reg;
                    end
                end

                4'h5: begin
                    next_hrdata = {sample_data_reg[15:8], 8'h0};
                end

                4'h6: begin
                    if (!hsize) begin
                        next_hrdata = {8'h00, f0_reg[7:0]};
                    end else begin
                        next_hrdata = f0_reg;
                    end
                end

                4'h7: begin
                    next_hrdata = {f0_reg[15:8], 8'h0};
                end

                4'h8: begin
                    if (!hsize) begin
                        next_hrdata = {8'h0, f1_reg[7:0]};
                    end else begin
                        next_hrdata = f1_reg;
                    end
                end

                4'h9: begin
                    next_hrdata = {f1_reg[15:8], 8'h0};
                end

                4'hA: begin
                    if (!hsize) begin
                        next_hrdata = {8'h0, f2_reg[7:0]};
                    end else begin
                        next_hrdata = f2_reg;
                    end
                end

                4'hB: begin
                    next_hrdata = {f2_reg[15:8], 8'h0};
                end

                4'hC: begin
                    if (!hsize) begin
                        next_hrdata = {8'h0, f3_reg[7:0]};
                    end else begin
                        next_hrdata = f3_reg;
                    end
                end
                
                4'hD: begin
                    next_hrdata = {f3_reg[15:8], 8'h00};
                end

                4'hE: begin
                    next_hrdata = {8'h0, {7'd0, new_coeff_set_reg}};
                end

                default: begin
                    next_hrdata = 16'h0;
                end
            endcase

            if ((valid_reg & write_reg) && (hsel & (htrans == 2'b10) & ~hwrite & ~hresp) && (addr_reg == haddr)) begin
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
    end

endmodule

