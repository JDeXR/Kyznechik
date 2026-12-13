module kuz_xor (
  input  logic [127:0] i_data,
  input  logic [127:0] i_key,
  output logic [127:0] o_data    // i_data ^ i_key
  );

  assign o_data = i_data ^ i_key;

endmodule