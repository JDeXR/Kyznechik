module kuz_shift_reg #(
  parameter DEPTH = 18
  ) (
  input  logic i_clk,
  input  logic i_rst,
  input  logic i_d,
  output logic o_q
  );

  logic [DEPTH-1:0] r_sr;

  always_ff @( posedge i_clk ) begin
    if(  i_rst  )
    r_sr <= {DEPTH{1'b0}};
    else
    r_sr <= {r_sr[DEPTH-2:0], i_d};
  end

  assign o_q = r_sr[DEPTH-1];

endmodule