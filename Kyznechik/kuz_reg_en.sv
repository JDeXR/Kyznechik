//   i_en    = 1 : o_q <= i_d
module kuz_reg_en #(
  parameter WIDTH = 128
  ) (
  input  logic             i_clk,
  input  logic             i_en,
  input  logic [WIDTH-1:0] i_d,
  output logic [WIDTH-1:0] o_q
  );

  always_ff @( posedge i_clk ) begin
    if( i_en )
    o_q <= i_d;
  end

endmodule
