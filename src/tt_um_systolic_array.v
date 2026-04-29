/*
 * Copyright (c) 2024 Your Name
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_systolic_array (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

    // Which bit if ui and uo for SPI interface
    localparam SCK_BIT      = 0;
    localparam MOSI_BIT     = 1;
    localparam CS_BIT       = 2;  // SPI frame start/stop, active low
    localparam MISO_BIT     = 0;
    localparam READY_BIT    = 1;
    localparam TESTING_BIT  = 2; // Only for testbench purposes
    localparam INREADY_BIT  = 3; // Expose SPI input reception readiness
    localparam VALID_BIT    = 4; // Indicates a valid frame was received



    reg rst_n_sync1, rst_n_sync2;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rst_n_sync1 <= 1'b0;
            rst_n_sync2 <= 1'b0;
        end else begin
            rst_n_sync1 <= 1'b1;
            rst_n_sync2 <= rst_n_sync1;
        end
    end

    wire rst = ~rst_n_sync2;

    /***************************************************************************
    // Convert active-low reset (rst_n) to active-high reset for internal modules
    wire rst = ~rst_n;
    ***************************************************************************/

    // Per instructions: ignore 'ena' (always 1 when powered).
    // Set bidirectional direction control statically: 0 = input (drive as inputs)
    assign uio_oe  = 8'b0;

    // Tie top-level outputs to zeros when unused (required)
    assign uio_out = 8'b0;

    // Prevent warnings about unused inputs/ports
    wire _unused = &{ena, 1'b0};


    reg  result_ready_flag;
    wire miso_out_bit;
    assign uo_out[MISO_BIT]   = miso_out_bit;
    assign uo_out[READY_BIT]  = result_ready_flag;
    assign uo_out[TESTING_BIT]= sa_out_ready; // For testing purposes
    assign uo_out[INREADY_BIT]= spi_rx_ready; // Host handshake ready
    assign uo_out[VALID_BIT]  = spi_sync_valid; // Frame completely valid
    assign uo_out[7:5]        = 3'b000;  //If not used need to be tied to 0

    // Registers to hold inputs to the systolic array
    reg [3:0] in_west0_data, in_west1_data, in_west2_data;
    reg        in_west0_valid, in_west1_valid, in_west2_valid;
    reg [3:0] in_north0_data, in_north1_data, in_north2_data;
    reg        in_north0_valid, in_north1_valid, in_north2_valid;

    //output wires
    wire        sa_out_ready;
    wire        sa_in_ready;
    reg         sa_out_ack_reg;
    // Results are 10 bits wide (3x3)
    wire [9:0] sa_out00, sa_out01, sa_out02;
    wire [9:0] sa_out10, sa_out11, sa_out12;
    wire [9:0] sa_out20, sa_out21, sa_out22;

    // Explicitly set systolic array parameters here to avoid tool warnings about implicit widths
    systolic_array #(.INPUT_DATA_WIDTH(4), .RESULT_DATA_WIDTH(10)) sa_inst (
    .clk(clk),
    .rst(rst),
    .out_ack(sa_out_ack_reg),

    .inp_west0_data  (in_west0_data),  .inp_west0_valid  (in_west0_valid),
    .inp_west1_data  (in_west1_data),  .inp_west1_valid  (in_west1_valid),
    .inp_west2_data  (in_west2_data),  .inp_west2_valid  (in_west2_valid),
    .inp_north0_data (in_north0_data), .inp_north0_valid (in_north0_valid),
    .inp_north1_data (in_north1_data), .inp_north1_valid (in_north1_valid),
    .inp_north2_data (in_north2_data), .inp_north2_valid (in_north2_valid),

    .out_ready(sa_out_ready),
    .in_ready(sa_in_ready),
    .out00(sa_out00), .out01(sa_out01), .out02(sa_out02),
    .out10(sa_out10), .out11(sa_out11), .out12(sa_out12),
    .out20(sa_out20), .out21(sa_out21), .out22(sa_out22)
    );


    reg sck_meta, sck_sync;
    reg sck_sync_d;
    reg mosi_meta, mosi_sync;
    reg cs_meta, cs_sync, cs_sync_d;

    // SPI handshake flags
    reg spi_rx_ready;
    reg spi_sync_valid;
    reg spi_transfer_active;
    reg spi_frame_done;

    // Shifts in data 4 bits at a time
    reg [3:0] data_shift_in;
    reg [1:0]  bit_count_in;   
    reg [4:0]  word_count; 
    reg [9:0]  data_shift_out;
    reg [3:0]  bit_count_out;  
    reg [3:0]  result_index;
    reg        miso_bit_reg;
    reg        wait_cnt;

    assign miso_out_bit = miso_bit_reg;

    // FSM states
    localparam [1:0] ST_WAIT   = 2'b00;
    localparam [1:0] ST_READ   = 2'b01;
    localparam [1:0] ST_OUTPUT = 2'b10;
    reg [1:0] state;

    // Synchronizer chain - only synchronize external inputs, not driven by other logic
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            sck_meta <= 1'b0;
            sck_sync <= 1'b0;
            sck_sync_d <= 1'b0;
            mosi_meta <= 1'b0;
            mosi_sync <= 1'b0;
            cs_meta <= 1'b1;
            cs_sync <= 1'b1;
            cs_sync_d <= 1'b1;
        end else begin
            // Synchronizer
            sck_meta <= ui_in[SCK_BIT];
            sck_sync <= sck_meta;
            sck_sync_d <= sck_sync;
            mosi_meta <= ui_in[MOSI_BIT];
            mosi_sync <= mosi_meta;

            cs_meta <= ui_in[CS_BIT];
            cs_sync <= cs_meta;
            cs_sync_d <= cs_sync;
        end 
    end 
    
    wire sck_rise = sck_sync & ~sck_sync_d;
    wire cs_fall = cs_sync_d & ~cs_sync;
    wire cs_rise = ~cs_sync_d & cs_sync;

    // Combined SPI and data output state machine
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            // SPI control signals
            spi_rx_ready <= 1'b1;
            spi_sync_valid <= 1'b0;
            spi_transfer_active <= 1'b0;
            spi_frame_done <= 1'b0;
            
            // SPI input shift registers
            data_shift_in   <= 4'd0;
            bit_count_in    <= 2'd0;
            word_count      <= 5'd0;
            
            // Output FSM and shift registers
            state           <= ST_WAIT;
            data_shift_out  <= 10'd0;
            bit_count_out   <= 4'd0;
            result_index    <= 4'd0;
            miso_bit_reg    <= 1'b0;
            result_ready_flag <= 1'b0;
            
            // Input data staging
            in_west0_valid  <= 1'b0;  in_west1_valid  <= 1'b0;  in_west2_valid  <= 1'b0;
            in_north0_valid <= 1'b0;  in_north1_valid <= 1'b0;  in_north2_valid <= 1'b0;
            wait_cnt  <= 1'b0;
            sa_out_ack_reg <= 1'b0;
        end else begin
            //MOVED FRAME LOGIC WITHIN THE SCK RISE

            sa_out_ack_reg <= 1'b0;
            // Default deassert valids in clk domain
            in_west0_valid  <= 1'b0;  in_west1_valid  <= 1'b0;  in_west2_valid  <= 1'b0;
            in_north0_valid <= 1'b0;  in_north1_valid <= 1'b0;  in_north2_valid <= 1'b0;
            if (sck_rise) begin
                

                // Start frame when CS is low instead of waiting on a single falling-edge pulse
                if (!cs_sync && !spi_transfer_active && !spi_frame_done) begin
                    spi_transfer_active <= 1'b1;
                    spi_rx_ready <= 1'b0;
                    spi_sync_valid <= 1'b0;
                    spi_frame_done <= 1'b0;
                    data_shift_in <= 4'd0;
                    bit_count_in <= 2'd0;
                    word_count <= 5'd0;
                end

                // Abort incomplete transfer
                if (cs_sync && !spi_frame_done) begin
                    spi_transfer_active <= 1'b0;
                    spi_sync_valid <= 1'b0;
                    spi_rx_ready <= 1'b1;
                end

                // Clear frame-done flag after CS returns high so the next frame can start cleanly
                if (cs_sync && spi_frame_done) begin
                    spi_frame_done <= 1'b0;
                    // Commented out line below as it would only stay high a single cycle and their is no issue with it staying high until next frame is sent anyways
                    // spi_sync_valid <= 1'b0;
                end


                
                // SPI receive only while CS active and transfer is in progress
                if (!cs_sync) begin
                    // Shift in starting with MSB of the word
                    data_shift_in <= { data_shift_in[2:0], mosi_sync };
                    bit_count_in <= bit_count_in + 1'b1;

                    // goes to register when 4 bits have been received
                    if (bit_count_in == 2'd3) begin 
                        bit_count_in <= 2'd0;

                        // Uses word count to determine FIFO for 3x3 case
                        // Matrix A row0 (3 elements) -> west0
                        if (word_count < 5'd3) begin
                            in_west0_data  <= { data_shift_in[2:0], mosi_sync };
                            in_west0_valid <= 1'b1;
                        // Matrix A row1 (3 elements) -> west1
                        end else if (word_count < 5'd6) begin
                            in_west1_data  <= { data_shift_in[2:0], mosi_sync };
                            in_west1_valid <= 1'b1;
                        // Matrix A row2 (3 elements) -> west2
                        end else if (word_count < 5'd9) begin
                            in_west2_data  <= { data_shift_in[2:0], mosi_sync };
                            in_west2_valid <= 1'b1;
                        // Matrix B col0 (3 elements) -> north0
                        end else if (word_count < 5'd12) begin
                            in_north0_data  <= { data_shift_in[2:0], mosi_sync };
                            in_north0_valid <= 1'b1;
                        // Matrix B col1 (3 elements) -> north1
                        end else if (word_count < 5'd15) begin
                            in_north1_data  <= { data_shift_in[2:0], mosi_sync };
                            in_north1_valid <= 1'b1;
                        // Matrix B col2 (3 elements) -> north2
                        end else begin
                            in_north2_data  <= { data_shift_in[2:0], mosi_sync };
                            in_north2_valid <= 1'b1;
                        end

                        if (word_count == 5'd17) begin
                            word_count <= 5'd0;
                            spi_transfer_active <= 1'b0;
                            spi_frame_done <= 1'b1;
                            spi_rx_ready <= 1'b1;
                            spi_sync_valid <= 1'b1;
                        end else begin
                            word_count <= word_count + 1'b1;
                        end
                    end
                end

                // FSM for outputting results
                case (state)
                    ST_WAIT: begin
                        state <= ST_WAIT;
                        // If the systolic array indicates results are ready, go read them immediately
                        if (sa_out_ready) begin
                            state <= ST_READ;
                        end
                    end 
                    ST_READ: begin
                        // Latch results from output registers (3x3)
                            result_index      <= 4'd0;
                            bit_count_out     <= 4'd0;
                            result_ready_flag <= 1'b1;

                            // Load out00 (10-bit result)
                            data_shift_out <= sa_out00;

                            // Output MSB of out00 first
                            miso_bit_reg <= sa_out00[9];

                        state <= ST_OUTPUT;
                    end 
                    ST_OUTPUT: begin
                        state <= ST_OUTPUT;
                        bit_count_out <= bit_count_out + 1'b1;
                        // Left shift by 1 to make next bit the MSB
                        data_shift_out <= { data_shift_out[8:0], 1'b0 };
                        miso_bit_reg   <= data_shift_out[8];
                        // Cycles through all 10 bits of the 9 result elements
                        if (bit_count_out == 4'd9) begin
                            if (result_index < 4'd8) begin 
                                result_index   <= result_index + 1'b1;
                                bit_count_out  <= 4'd0;
                                case (result_index + 1'b1)
                                    4'd1:  data_shift_out <= sa_out01;
                                    4'd2:  data_shift_out <= sa_out02;
                                    4'd3:  data_shift_out <= sa_out10;
                                    4'd4:  data_shift_out <= sa_out11;
                                    4'd5:  data_shift_out <= sa_out12;
                                    4'd6:  data_shift_out <= sa_out20;
                                    4'd7:  data_shift_out <= sa_out21;
                                    4'd8:  data_shift_out <= sa_out22;
                                endcase
                                // Instant shift out of MSB like was done for out00
                                miso_bit_reg <= (result_index == 4'd0)  ? sa_out01[9] :
                                                (result_index == 4'd1)  ? sa_out02[9] :
                                                (result_index == 4'd2)  ? sa_out10[9] :
                                                (result_index == 4'd3)  ? sa_out11[9] :
                                                (result_index == 4'd4)  ? sa_out12[9] :
                                                (result_index == 4'd5)  ? sa_out20[9] :
                                                (result_index == 4'd6)  ? sa_out21[9] :
                                                                        sa_out22[9];
                            end else begin 
                                result_ready_flag <= 1'b0;
                                sa_out_ack_reg <= 1'b1;
                                state <= ST_WAIT;
                            end
                        end
                    end 
                endcase
            end
        end
    end
endmodule
