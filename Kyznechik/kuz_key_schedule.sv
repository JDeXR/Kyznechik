//   F[Ci](a1, a0) = ( L(S(a1 ^ Ci)) ^ a0 ,  a1 )
module kuz_key_schedule (
  input  logic         i_clk,
  input  logic         i_rst,
  input  logic         i_start,
  input  logic [255:0] i_key,
  output logic [127:0] o_key1,
  output logic [127:0] o_key2,
  output logic [127:0] o_key3,
  output logic [127:0] o_key4,
  output logic [127:0] o_key5,
  output logic [127:0] o_key6,
  output logic [127:0] o_key7,
  output logic [127:0] o_key8,
  output logic [127:0] o_key9,
  output logic [127:0] o_key10,
  output logic         o_busy,
  output logic         o_done
  );

  function logic [127:0] f_const( input logic [4:0] idx );
    case( idx )
      5'd0 : f_const = 128'h6EA276726C487AB85D27BD10DD849401;   // C1
      5'd1 : f_const = 128'hDC87ECE4D890F4B3BA4EB92079CBEB02;   // C2
      5'd2 : f_const = 128'hB2259A96B4D88E0BE7690430A44F7F03;   // C3
      5'd3 : f_const = 128'h7BCD1B0B73E32BA5B79CB140F2551504;   // C4
      5'd4 : f_const = 128'h156F6D791FAB511DEABB0C502FD18105;   // C5
      5'd5 : f_const = 128'hA74AF7EFAB73DF160DD208608B9EFE06;   // C6
      5'd6 : f_const = 128'hC9E8819DC73BA5AE50F5B570561A6A07;   // C7
      5'd7 : f_const = 128'hF6593616E6055689ADFBA18027AA2A08;   // C8
      5'd8 : f_const = 128'h98FB40648A4D2C31F0DC1C90FA2EBE09;   // C9
      5'd9 : f_const = 128'h2ADEDAF23E95A23A17B518A05E61C10A;   // C10
      5'd10: f_const = 128'h447CAC8052DDD8824A92A5B083E5550B;   // C11
      5'd11: f_const = 128'h8D942D1D95E67D2C1A6710C0D5FF3F0C;   // C12
      5'd12: f_const = 128'hE3365B6FF9AE07944740ADD0087BAB0D;   // C13
      5'd13: f_const = 128'h5113C1F94D76899FA029A9E0AC34D40E;   // C14
      5'd14: f_const = 128'h3FB1B78B213EF327FD0E14F071B0400F;   // C15
      5'd15: f_const = 128'h2FB26C2C0F0AACD1993581C34E975410;   // C16
      5'd16: f_const = 128'h41101A5E6342D669C4123CD39313C011;   // C17
      5'd17: f_const = 128'hF33580C8D79A5862237B38E3375CBF12;   // C18
      5'd18: f_const = 128'h9D97F6BABBD222DA7E5C85F3EAD82B13;   // C19
      5'd19: f_const = 128'h547F77277CE987742EA93083BCC24114;   // C20
      5'd20: f_const = 128'h3ADD015510A1FDCC738E8D936146D515;   // C21
      5'd21: f_const = 128'h88F89BC3A47973C794E789A3C509AA16;   // C22
      5'd22: f_const = 128'hE65AEDB1C831097FC9C034B3188D3E17;   // C23
      5'd23: f_const = 128'hD9EB5A3AE90FFA5834CE2043693D7E18;   // C24
      5'd24: f_const = 128'hB7492C48854780E069E99D53B4B9EA19;   // C25
      5'd25: f_const = 128'h056CB6DE319F0EEB8E80996310F6951A;   // C26
      5'd26: f_const = 128'h6BCEC0AC5DD77453D3A72473CD72011B;   // C27
      5'd27: f_const = 128'hA22641319AECD1FD835291039B686B1C;   // C28
      5'd28: f_const = 128'hCC843743F6A4AB45DE752C1346ECFF1D;   // C29
      5'd29: f_const = 128'h7EA1ADD5427C254E391C2823E2A3801E;   // C30
      5'd30: f_const = 128'h1003DBA72E345FF6643B95333F27141F;   // C31
      5'd31: f_const = 128'h5EA7D8581E149B61F16AC1459CEDA820;   // C32
      default: f_const = 128'h00000000000000000000000000000000;
    endcase
endfunction

localparam [1:0] ACT_IDLE = 2'd0;
localparam [1:0] ACT_LOAD = 2'd1;
localparam [1:0] ACT_STEP = 2'd2;
localparam [1:0] ACT_WAIT = 2'd3;

logic [127:0] r_a1;
logic [127:0] r_a0;
logic [4:0]   r_iter;
logic [1:0]   r_phase;

logic [127:0] w_c;
logic [127:0] w_x;        // a1 ^ Ci
logic [127:0] w_s;
logic [127:0] w_l;
logic [127:0] w_new_a1;   // L(S(a1 ^ Ci)) ^ a0

logic [1:0]   w_act;
logic         w_busy_en,  w_busy_d;
logic         w_done_en,  w_done_d;
logic         w_iter_en;
logic [4:0]   w_iter_d;
logic         w_phase_en;
logic [1:0]   w_phase_d;
logic         w_a_en;
logic [127:0] w_a1_d;
logic [127:0] w_a0_d;
logic         w_en_k12;
logic         w_en_k34;
logic         w_en_k56;
logic         w_en_k78;
logic         w_en_k910;

assign w_c = f_const(r_iter);

kuz_xor kuz_xor_c_inst (
.i_data (r_a1),
.i_key  (w_c),
.o_data (w_x)
);

kuz_s_perm kuz_s_perm_inst (
.i_data (w_x),
.i_clk  (i_clk),
.o_data (w_s)
);

kuz_l_perm kuz_l_perm_inst (
.i_data (w_s),
.i_clk  (i_clk),
.o_data (w_l)
);

kuz_xor kuz_xor_f_inst (
.i_data (w_l),
.i_key  (r_a0),
.o_data (w_new_a1)
);

assign w_act = (i_start && !o_busy) ? ACT_LOAD :
(o_busy ? ((r_phase == 2'd2) ? ACT_STEP : ACT_WAIT) : ACT_IDLE);

always_comb begin
  // On reset, write zero only to the control registers.
  w_busy_en  = i_rst;  w_busy_d  = 1'b0;
  w_done_en  = i_rst;  w_done_d  = 1'b0;
  w_iter_en  = i_rst;  w_iter_d  = 5'd0;
  w_phase_en = i_rst;  w_phase_d = 2'd0;
  w_a_en     = 1'b0;
  w_a1_d     = 128'h0;
  w_a0_d     = 128'h0;
  w_en_k12   = 1'b0;
  w_en_k34   = 1'b0;
  w_en_k56   = 1'b0;
  w_en_k78   = 1'b0;
  w_en_k910  = 1'b0;

  case( i_rst ? ACT_IDLE : w_act )

    ACT_LOAD: begin
      w_a_en     = 1'b1;
      w_a1_d     = i_key[255:128];
      w_a0_d     = i_key[127:0];
      w_en_k12   = 1'b1;
      w_iter_en  = 1'b1;  w_iter_d  = 5'd0;
      w_phase_en = 1'b1;  w_phase_d = 2'd0;
      w_busy_en  = 1'b1;  w_busy_d  = 1'b1;
      w_done_en  = 1'b1;  w_done_d  = 1'b0;
    end

    ACT_STEP: begin
      w_a_en     = 1'b1;
      w_a1_d     = w_new_a1;
      w_a0_d     = r_a1;
      w_iter_en  = 1'b1;  w_iter_d  = r_iter + 5'd1;
      w_phase_en = 1'b1;  w_phase_d = 2'd0;
      case( r_iter )
        5'd7:  w_en_k34  = 1'b1;
        5'd15: w_en_k56  = 1'b1;
        5'd23: w_en_k78  = 1'b1;
        5'd31: begin
          w_en_k910 = 1'b1;
          w_busy_en = 1'b1;  w_busy_d = 1'b0;
          w_done_en = 1'b1;  w_done_d = 1'b1;
        end
        default: begin
        end
      endcase
    end

    ACT_WAIT: begin
      w_phase_en = 1'b1;  w_phase_d = r_phase + 2'd1;
    end

    default: begin
    end

  endcase
end

kuz_reg_en #(.WIDTH(1)) kuz_reg_busy_inst (
.i_clk   (i_clk),
.i_en    (w_busy_en),
.i_d     (w_busy_d),
.o_q     (o_busy)
);

kuz_reg_en #(.WIDTH(1)) kuz_reg_done_inst (
.i_clk   (i_clk),
.i_en    (w_done_en),
.i_d     (w_done_d),
.o_q     (o_done)
);

kuz_reg_en #(.WIDTH(5)) kuz_reg_iter_inst (
.i_clk   (i_clk),
.i_en    (w_iter_en),
.i_d     (w_iter_d),
.o_q     (r_iter)
);

kuz_reg_en #(.WIDTH(2)) kuz_reg_phase_inst (
.i_clk   (i_clk),
.i_en    (w_phase_en),
.i_d     (w_phase_d),
.o_q     (r_phase)
);

logic         en       [0:5];
logic [127:0] d_first  [0:5];
logic [127:0] d_second [0:5];
logic [127:0] q_first  [0:5];
logic [127:0] q_second [0:5];

assign en[0] = w_a_en;
assign en[1] = w_en_k12;
assign en[2] = w_en_k34;
assign en[3] = w_en_k56;
assign en[4] = w_en_k78;
assign en[5] = w_en_k910;

assign d_first[0] = w_a1_d;
assign d_first[1] = i_key[255:128];
assign d_first[2] = w_new_a1;
assign d_first[3] = w_new_a1;
assign d_first[4] = w_new_a1;
assign d_first[5] = w_new_a1;

assign d_second[0] = w_a0_d;
assign d_second[1] = i_key[127:0];
assign d_second[2] = r_a1;
assign d_second[3] = r_a1;
assign d_second[4] = r_a1;
assign d_second[5] = r_a1;

assign r_a1    = q_first[0];
assign r_a0    = q_second[0];
assign o_key1  = q_first[1];
assign o_key2  = q_second[1];
assign o_key3  = q_first[2];
assign o_key4  = q_second[2];
assign o_key5  = q_first[3];
assign o_key6  = q_second[3];
assign o_key7  = q_first[4];
assign o_key8  = q_second[4];
assign o_key9  = q_first[5];
assign o_key10 = q_second[5];

genvar i;
generate
  for (i = 0; i < 6; i = i + 1) begin : gen_key_schedule_regs
    always_ff @(posedge i_clk) begin
      if (en[i]) begin
        q_first[i]  <= d_first[i];
        q_second[i] <= d_second[i];
      end
    end
  end
endgenerate

endmodule
