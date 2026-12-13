module kuz_s_perm (
  input  logic [127:0] i_data,
  input  logic         i_clk,
  output logic [127:0] o_data
  );

  import kuz_tables_pkg::*;

  integer i;

  always_ff @( posedge i_clk ) begin
    for( i = 0; i < 16; i = i + 1 ) begin
      o_data[8*i +: 8] <= PI[i_data[8*i +: 8]];
    end
  end

endmodule