//   round_bus[1..9] = T1..T9, state_out = registered T10
module kuz_encrypt (
  input  logic         i_clk,
  input  logic [127:0] state_in,
  input  logic [127:0] i_key1,
  input  logic [127:0] i_key2,
  input  logic [127:0] i_key3,
  input  logic [127:0] i_key4,
  input  logic [127:0] i_key5,
  input  logic [127:0] i_key6,
  input  logic [127:0] i_key7,
  input  logic [127:0] i_key8,
  input  logic [127:0] i_key9,
  input  logic [127:0] i_key10,
  output logic [127:0] state_out
);

logic [127:0] round_bus  [0:8+1];
logic [127:0] round_keys [0:8];
logic [127:0] w_final;

assign round_keys[0] = i_key1;
assign round_keys[1] = i_key2;
assign round_keys[2] = i_key3;
assign round_keys[3] = i_key4;
assign round_keys[4] = i_key5;
assign round_keys[5] = i_key6;
assign round_keys[6] = i_key7;
assign round_keys[7] = i_key8;
assign round_keys[8] = i_key9;

assign round_bus[0] = state_in;

genvar i;
generate for( i = 0; i < 9; i = i + 1 ) begin : gen_rounds
    kuz_round kuz_round_inst (
    .state_in  (round_bus[i]),
    .i_key     (round_keys[i]),
    .i_clk     (i_clk),
    .state_out (round_bus[i+1])
    );
  end
endgenerate

kuz_xor kuz_xor_final_inst (
.i_data (round_bus[9]),
.i_key  (i_key10),
.o_data (w_final)
);

always_ff @( posedge i_clk ) begin
  state_out <= w_final;
end

endmodule
