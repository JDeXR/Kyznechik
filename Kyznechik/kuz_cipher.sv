module kuz_cipher (
  input  logic         i_clk,
  input  logic         i_rst,

  input  logic         i_key_start,
  input  logic [255:0] i_key,
  output logic         o_key_busy,
  output logic         o_key_ready,

  input  logic         i_valid,
  input  logic [127:0] state_in,
  output logic         o_valid,
  output logic [127:0] state_out
  );

  logic [127:0] w_key1;
  logic [127:0] w_key2;
  logic [127:0] w_key3;
  logic [127:0] w_key4;
  logic [127:0] w_key5;
  logic [127:0] w_key6;
  logic [127:0] w_key7;
  logic [127:0] w_key8;
  logic [127:0] w_key9;
  logic [127:0] w_key10;

  logic         w_vld_in;

  kuz_key_schedule kuz_key_schedule_inst (
  .i_clk   (i_clk),
  .i_rst   (i_rst),
  .i_start (i_key_start),
  .i_key   (i_key),
  .o_key1  (w_key1),
  .o_key2  (w_key2),
  .o_key3  (w_key3),
  .o_key4  (w_key4),
  .o_key5  (w_key5),
  .o_key6  (w_key6),
  .o_key7  (w_key7),
  .o_key8  (w_key8),
  .o_key9  (w_key9),
  .o_key10 (w_key10),
  .o_busy  (o_key_busy),
  .o_done  (o_key_ready)
  );

  kuz_encrypt kuz_encrypt_inst (
  .i_clk     (i_clk),
  .state_in  (state_in),
  .i_key1    (w_key1),
  .i_key2    (w_key2),
  .i_key3    (w_key3),
  .i_key4    (w_key4),
  .i_key5    (w_key5),
  .i_key6    (w_key6),
  .i_key7    (w_key7),
  .i_key8    (w_key8),
  .i_key9    (w_key9),
  .i_key10   (w_key10),
  .state_out (state_out)
  );

  assign w_vld_in = i_valid && o_key_ready;

  // Nine two-cycle rounds and the registered final XOR.
  kuz_shift_reg #(.DEPTH(9*2 + 1)) kuz_vld_sr_inst (
  .i_clk   (i_clk),
  .i_rst   (i_rst),
  .i_d     (w_vld_in),
  .o_q     (o_valid)
  );

endmodule
