module delay_line #(parameter W=4, parameter D=0) (
    input  wire        clk,
    input  wire        rst,
    input  wire        en,
    input  wire [W-1:0] din,
    output wire [W-1:0] dout
);
generate
  if (D==0) begin
    assign dout = din; 
  end else if (D==1) begin
    reg [W-1:0] r0;
    always @(posedge clk or posedge rst)
      if (rst)      r0 <= {W{1'b0}};
      else if (en)  r0 <= din;
    assign dout = r0;
  end else if (D==2) begin
    reg [W-1:0] r0, r1;
    always @(posedge clk or posedge rst)
      if (rst) begin r0 <= 0; r1 <= 0; end
      else if (en) begin r0 <= din; r1 <= r0; end
    assign dout = r1;
  end else if (D==3) begin
    reg [W-1:0] r0, r1, r2;
    always @(posedge clk or posedge rst)
      if (rst) begin r0 <= 0; r1 <= 0; r2 <= 0; end
      else if (en) begin r0 <= din; r1 <= r0; r2 <= r1; end
    assign dout = r2;
  end
  // extend pattern if you need larger D
endgenerate
endmodule
