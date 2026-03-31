module systolic_array #(
    parameter INPUT_DATA_WIDTH = 4,
    parameter RESULT_DATA_WIDTH = 10
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        out_ack,

    input  wire [INPUT_DATA_WIDTH-1:0] inp_west0_data,  input wire inp_west0_valid,
    input  wire [INPUT_DATA_WIDTH-1:0] inp_west1_data,  input wire inp_west1_valid,
    input  wire [INPUT_DATA_WIDTH-1:0] inp_west2_data,  input wire inp_west2_valid,

    input  wire [INPUT_DATA_WIDTH-1:0] inp_north0_data, input wire inp_north0_valid,
    input  wire [INPUT_DATA_WIDTH-1:0] inp_north1_data, input wire inp_north1_valid,
    input  wire [INPUT_DATA_WIDTH-1:0] inp_north2_data, input wire inp_north2_valid,

    output wire        out_ready,
    output wire        in_ready,
    output wire [RESULT_DATA_WIDTH-1:0] out00, out01, out02,
    output wire [RESULT_DATA_WIDTH-1:0] out10, out11, out12,
    output wire [RESULT_DATA_WIDTH-1:0] out20, out21, out22
);
    function integer clog2;
    input integer value;
          integer temp;
    begin
        temp = value - 1;
        for (clog2 = 0; temp > 0; clog2 = clog2 + 1) begin
            temp = temp >> 1;
        end
    end
    endfunction

    localparam integer MAT_SIZE      = 3;
    localparam integer PIPE_LATENCY  = (MAT_SIZE*2 - 1);

    reg [INPUT_DATA_WIDTH*3-1:0] west0_reg;
    reg [INPUT_DATA_WIDTH*3-1:0] west1_reg;
    reg [INPUT_DATA_WIDTH*3-1:0] west2_reg;
    reg [INPUT_DATA_WIDTH*3-1:0] north0_reg;
    reg [INPUT_DATA_WIDTH*3-1:0] north1_reg;
    reg [INPUT_DATA_WIDTH*3-1:0] north2_reg;

    reg [1:0] west0_cnt, west1_cnt, west2_cnt;
    reg [1:0] north0_cnt, north1_cnt, north2_cnt;

    wire [INPUT_DATA_WIDTH-1:0] west0_dout, west1_dout, west2_dout;
    wire [INPUT_DATA_WIDTH-1:0] north0_dout, north1_dout, north2_dout;

    // Muxes to select from registers going to PEs
    assign west0_dout  = (feed_cnt == 2'd1) ? west0_reg[INPUT_DATA_WIDTH-1:0] :
                         (feed_cnt == 2'd2) ? west0_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] :
                         west0_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2];
    assign west1_dout  = (feed_cnt == 2'd1) ? west1_reg[INPUT_DATA_WIDTH-1:0] :
                         (feed_cnt == 2'd2) ? west1_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] :
                         west1_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2];
    assign west2_dout  = (feed_cnt == 2'd1) ? west2_reg[INPUT_DATA_WIDTH-1:0] :
                         (feed_cnt == 2'd2) ? west2_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] :
                         west2_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2];
    assign north0_dout = (feed_cnt == 2'd1) ? north0_reg[INPUT_DATA_WIDTH-1:0] :
                         (feed_cnt == 2'd2) ? north0_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] :
                         north0_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2];
    assign north1_dout = (feed_cnt == 2'd1) ? north1_reg[INPUT_DATA_WIDTH-1:0] :
                         (feed_cnt == 2'd2) ? north1_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] :
                         north1_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2];
    assign north2_dout = (feed_cnt == 2'd1) ? north2_reg[INPUT_DATA_WIDTH-1:0] :
                         (feed_cnt == 2'd2) ? north2_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] :
                         north2_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2];

    // Track if all input data has been loaded
    wire all_west_loaded  = (west0_cnt == MAT_SIZE) & (west1_cnt == MAT_SIZE) & (west2_cnt == MAT_SIZE);
    wire all_north_loaded = (north0_cnt == MAT_SIZE) & (north1_cnt == MAT_SIZE) & (north2_cnt == MAT_SIZE);
    wire all_have_data = all_west_loaded & all_north_loaded;

    // Load data into registers when valid
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            west0_cnt <= 0; west1_cnt <= 0; west2_cnt <= 0;
            north0_cnt <= 0; north1_cnt <= 0; north2_cnt <= 0;
            west0_reg <= 0; west1_reg <= 0; west2_reg <= 0;
            north0_reg <= 0; north1_reg <= 0; north2_reg <= 0;
        end else if (state == ST_FLUSH && flush_cnt == PIPE_LATENCY) begin
            // Reset counters when leaving FLUSH state back to IDLE (allow next data to be loaded)
            west0_cnt <= 0; west1_cnt <= 0; west2_cnt <= 0;
            north0_cnt <= 0; north1_cnt <= 0; north2_cnt <= 0;
        end else begin
            if (!out_valid_reg) begin
                if (inp_west0_valid && (west0_cnt < MAT_SIZE)) begin
                case (west0_cnt)
                    2'd0: west0_reg[INPUT_DATA_WIDTH-1:0] <= inp_west0_data;
                    2'd1: west0_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] <= inp_west0_data;
                    2'd2: west0_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2] <= inp_west0_data;
                endcase
                west0_cnt <= west0_cnt + 1;
                end
                if (inp_west1_valid && (west1_cnt < MAT_SIZE)) begin
                case (west1_cnt)
                    2'd0: west1_reg[INPUT_DATA_WIDTH-1:0] <= inp_west1_data;
                    2'd1: west1_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] <= inp_west1_data;
                    2'd2: west1_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2] <= inp_west1_data;
                endcase
                west1_cnt <= west1_cnt + 1;
                end
                if (inp_west2_valid && (west2_cnt < MAT_SIZE)) begin
                case (west2_cnt)
                    2'd0: west2_reg[INPUT_DATA_WIDTH-1:0] <= inp_west2_data;
                    2'd1: west2_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] <= inp_west2_data;
                    2'd2: west2_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2] <= inp_west2_data;
                endcase
                west2_cnt <= west2_cnt + 1;
                end
                if (inp_north0_valid && (north0_cnt < MAT_SIZE)) begin
                case (north0_cnt)
                    2'd0: north0_reg[INPUT_DATA_WIDTH-1:0] <= inp_north0_data;
                    2'd1: north0_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] <= inp_north0_data;
                    2'd2: north0_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2] <= inp_north0_data;
                endcase
                north0_cnt <= north0_cnt + 1;
                end
                if (inp_north1_valid && (north1_cnt < MAT_SIZE)) begin
                case (north1_cnt)
                    2'd0: north1_reg[INPUT_DATA_WIDTH-1:0] <= inp_north1_data;
                    2'd1: north1_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] <= inp_north1_data;
                    2'd2: north1_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2] <= inp_north1_data;
                endcase
                north1_cnt <= north1_cnt + 1;
                end
                if (inp_north2_valid && (north2_cnt < MAT_SIZE)) begin
                case (north2_cnt)
                    2'd0: north2_reg[INPUT_DATA_WIDTH-1:0] <= inp_north2_data;
                    2'd1: north2_reg[INPUT_DATA_WIDTH*2-1:INPUT_DATA_WIDTH] <= inp_north2_data;
                    2'd2: north2_reg[INPUT_DATA_WIDTH*3-1:INPUT_DATA_WIDTH*2] <= inp_north2_data;
                endcase
                north2_cnt <= north2_cnt + 1;
                end
            end
        end
    end

    wire feed_rd_en = (state == ST_FEED) && (feed_cnt < (MAT_SIZE));

    // FSM
    localparam [1:0] ST_IDLE = 2'd0, ST_FEED = 2'd1, ST_FLUSH = 2'd2;
    localparam integer FEED_CYCLES = (MAT_SIZE + (MAT_SIZE - 1));
    localparam integer FEED_CNT_WIDTH  = clog2(FEED_CYCLES);
    localparam integer FLUSH_CNT_WIDTH = clog2(PIPE_LATENCY);

    reg [1:0] state, state_n;
    reg [FEED_CNT_WIDTH-1:0] feed_cnt;
    reg [FLUSH_CNT_WIDTH-1:0] flush_cnt;

    always @(*) begin
        state_n = state;
        case (state)
            ST_IDLE:  state_n = (all_have_data && !out_valid_reg) ? ST_FEED : ST_IDLE;
            ST_FEED:  state_n = (feed_cnt == FEED_CYCLES-1) ? ST_FLUSH : ST_FEED;
            ST_FLUSH: begin 
                if (flush_cnt == PIPE_LATENCY) begin
                    state_n = ST_IDLE;
                end else begin
                    state_n = ST_FLUSH;
                end
            end
            default:  state_n = ST_IDLE;
        endcase
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state     <= ST_IDLE;
            feed_cnt  <= 0;
            flush_cnt <= 0;
        end else begin
            state <= state_n;
            case (state)
                ST_IDLE: begin
                    feed_cnt  <= 0;
                    flush_cnt <= 0;
                end
                ST_FEED: begin
                    flush_cnt <= 0;
                    feed_cnt <= feed_cnt + 1;
                end
                ST_FLUSH: begin
                    feed_cnt  <= 0;
                    flush_cnt <= flush_cnt + 1;
                end
            endcase
        end
    end

    // Inputs are zeroed when idle
    wire active = (state != ST_IDLE);

    // PE reset logic - moved here so we can use pe_rst_dl for delay line resets
    reg need_clear;
    reg pe_rst_sig;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            need_clear <= 1'b0;
            pe_rst_sig <= 1'b0;
        end else begin
            pe_rst_sig <= 1'b0;
            // Set need_clear when results are being written (wr_results detected)
            // We detect this by checking if we're transitioning from FLUSH to IDLE and results are ready
            if ((state == ST_FLUSH) && (flush_cnt == PIPE_LATENCY-1)) begin
                need_clear <= 1'b1;
            end
            // After need_clear is set, pulse PE reset on the next cycle
            if (need_clear) begin
                pe_rst_sig <= 1'b1;
                need_clear <= 1'b0;
            end
        end
    end
    wire pe_rst_dl = rst | pe_rst_sig;  // For delay line reset

    reg feed_valid;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            feed_valid <= 1'b0;
        end else begin
            feed_valid <= feed_rd_en;
        end
    end

    wire feeding_data = (state == ST_FEED) && feed_valid;

    //MUXES to stop accepting FIFO but continue propagating PEs
    wire [INPUT_DATA_WIDTH-1:0] west0_src  = feeding_data ? west0_dout  : {INPUT_DATA_WIDTH{1'b0}};
    wire [INPUT_DATA_WIDTH-1:0] west1_src  = feeding_data ? west1_dout  : {INPUT_DATA_WIDTH{1'b0}};
    wire [INPUT_DATA_WIDTH-1:0] west2_src  = feeding_data ? west2_dout  : {INPUT_DATA_WIDTH{1'b0}};
    wire [INPUT_DATA_WIDTH-1:0] north0_src = feeding_data ? north0_dout : {INPUT_DATA_WIDTH{1'b0}};
    wire [INPUT_DATA_WIDTH-1:0] north1_src = feeding_data ? north1_dout : {INPUT_DATA_WIDTH{1'b0}};
    wire [INPUT_DATA_WIDTH-1:0] north2_src = feeding_data ? north2_dout : {INPUT_DATA_WIDTH{1'b0}};


    // Delay lines to align inputs - also reset via pe_rst_dl to clear pipeline between computations
    wire [INPUT_DATA_WIDTH-1:0] west0_in_d, west1_in_d, west2_in_d;
    wire [INPUT_DATA_WIDTH-1:0] north0_in_d, north1_in_d, north2_in_d;

    delay_line #(.W(INPUT_DATA_WIDTH), .D(0)) dl_w0  (.clk(clk), .rst(pe_rst_dl), .en(active), .din(west0_src),  .dout(west0_in_d));
    delay_line #(.W(INPUT_DATA_WIDTH), .D(1)) dl_w1  (.clk(clk), .rst(pe_rst_dl), .en(active), .din(west1_src),  .dout(west1_in_d));
    delay_line #(.W(INPUT_DATA_WIDTH), .D(2)) dl_w2  (.clk(clk), .rst(pe_rst_dl), .en(active), .din(west2_src),  .dout(west2_in_d));

    delay_line #(.W(INPUT_DATA_WIDTH), .D(0)) dl_n0  (.clk(clk), .rst(pe_rst_dl), .en(active), .din(north0_src), .dout(north0_in_d));
    delay_line #(.W(INPUT_DATA_WIDTH), .D(1)) dl_n1  (.clk(clk), .rst(pe_rst_dl), .en(active), .din(north1_src), .dout(north1_in_d));
    delay_line #(.W(INPUT_DATA_WIDTH), .D(2)) dl_n2  (.clk(clk), .rst(pe_rst_dl), .en(active), .din(north2_src), .dout(north2_in_d));


    wire [INPUT_DATA_WIDTH-1:0] s0,s1,s2,s3,s4,s5,s6,s7,s8;
    wire [INPUT_DATA_WIDTH-1:0] e0,e1,e2,e3,e4,e5,e6,e7,e8;
    wire [RESULT_DATA_WIDTH-1:0] r0,r1,r2,r3,r4,r5,r6,r7,r8;


    // systolic arrays are ready to output.
    wire SA_done = (state == ST_FLUSH) && (flush_cnt == PIPE_LATENCY-1);
    // Make write enable synchronous so FIFOs sample it on clock edge when data is stable
    reg wr_results_reg;
    always @(posedge clk or posedge rst) begin
        if (rst) wr_results_reg <= 1'b0;
        else wr_results_reg <= SA_done;
    end
    wire wr_results = wr_results_reg;

    
    wire did_clear = pe_rst_sig;

    wire pe_rst = rst | pe_rst_sig;

    // Output registers for results (single sample, no FIFOs)
    reg [RESULT_DATA_WIDTH-1:0] out00_reg, out01_reg, out02_reg;
    reg [RESULT_DATA_WIDTH-1:0] out10_reg, out11_reg, out12_reg;
    reg [RESULT_DATA_WIDTH-1:0] out20_reg, out21_reg, out22_reg;
    reg out_valid_reg;

    assign out00 = out00_reg;
    assign out01 = out01_reg;
    assign out02 = out02_reg;
    assign out10 = out10_reg;
    assign out11 = out11_reg;
    assign out12 = out12_reg;
    assign out20 = out20_reg;
    assign out21 = out21_reg;
    assign out22 = out22_reg;
    assign out_ready = out_valid_reg;
    assign in_ready = !out_valid_reg && (state == ST_IDLE);

    // Latch results when computation completes
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            out00_reg <= 0; out01_reg <= 0; out02_reg <= 0;
            out10_reg <= 0; out11_reg <= 0; out12_reg <= 0;
            out20_reg <= 0; out21_reg <= 0; out22_reg <= 0;
            out_valid_reg <= 1'b0;
        end else begin
            if (wr_results) begin
                out00_reg <= r0; out01_reg <= r1; out02_reg <= r2;
                out10_reg <= r3; out11_reg <= r4; out12_reg <= r5;
                out20_reg <= r6; out21_reg <= r7; out22_reg <= r8;
                out_valid_reg <= 1'b1;
            end
            // Clear valid only when the top level acknowledges consumption
            if (out_ack) begin
                out_valid_reg <= 1'b0;
            end
        end
    end

    // 3x3 PEs
    UsrSysblock pe0 (.clk(clk),.rst(pe_rst),.inp_north(north0_in_d),.inp_west(west0_in_d), .outp_south(s0),.outp_east(e0),.result(r0));
    UsrSysblock pe1 (.clk(clk),.rst(pe_rst),.inp_north(north1_in_d),.inp_west(e0), .outp_south(s1),.outp_east(e1),.result(r1));
    UsrSysblock pe2 (.clk(clk),.rst(pe_rst),.inp_north(north2_in_d),.inp_west(e1), .outp_south(s2),.outp_east(e2),.result(r2));

    UsrSysblock pe3 (.clk(clk),.rst(pe_rst),.inp_north(s0),.inp_west(west1_in_d), .outp_south(s3),.outp_east(e3),.result(r3));
    UsrSysblock pe4 (.clk(clk),.rst(pe_rst),.inp_north(s1),.inp_west(e3), .outp_south(s4),.outp_east(e4),.result(r4));
    UsrSysblock pe5 (.clk(clk),.rst(pe_rst),.inp_north(s2),.inp_west(e4), .outp_south(s5),.outp_east(e5),.result(r5));

    UsrSysblock pe6 (.clk(clk),.rst(pe_rst),.inp_north(s3),.inp_west(west2_in_d), .outp_south(s6),.outp_east(e6),.result(r6));
    UsrSysblock pe7 (.clk(clk),.rst(pe_rst),.inp_north(s4),.inp_west(e6), .outp_south(s7),.outp_east(e7),.result(r7));
    UsrSysblock pe8 (.clk(clk),.rst(pe_rst),.inp_north(s5),.inp_west(e7), .outp_south(s8),.outp_east(e8),.result(r8));

endmodule
