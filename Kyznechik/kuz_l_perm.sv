module kuz_l_perm (
  input  logic [127:0] i_data,
  input  logic         i_clk,
  output logic [127:0] o_data
  );

  import kuz_tables_pkg::*;

  // Four 256x128 ROMs per L stage leave room for the S-boxes on EP4CE115.
  localparam BLOCK_ROWS = 4;
  logic [127:0] lut [0:15];
  logic [127:0] r_logic;

  genvar i;
  generate
    for (i = 0; i < BLOCK_ROWS; i = i + 1) begin : gen_block
      kuz_l_rom #(.INDEX(i)) bank (i_clk, i_data[8*i +: 8], lut[i]);
    end
    for (i = BLOCK_ROWS; i < 16; i = i + 1) begin : gen_logic
      assign lut[i] = L_TAB[i][i_data[8*i +: 8]];
    end
  endgenerate

  // Register each path once, before the XOR for ROMs and after it for logic.
  always_ff @(posedge i_clk)
    r_logic <= (lut[4] ^ lut[5] ^ lut[6] ^ lut[7]) ^
               (lut[8] ^ lut[9] ^ lut[10] ^ lut[11]) ^
               (lut[12] ^ lut[13] ^ lut[14] ^ lut[15]);

  assign o_data = r_logic ^ lut[0] ^ lut[1] ^ lut[2] ^ lut[3];
endmodule

module kuz_l_rom #(parameter INDEX = 0) (
  input logic i_clk,
  input logic [7:0] addr,
  output logic [127:0] q
  );
  import kuz_tables_pkg::*;
  (* ram_style = "block", romstyle = "M9K" *) logic [127:0] rom [0:255];
  initial rom = L_TAB[INDEX];
  always_ff @(posedge i_clk)
    q <= rom[addr];
endmodule

