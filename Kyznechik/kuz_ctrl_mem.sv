module kuz_ctrl_mem #(
  parameter int ADDR_WIDTH = 7
  ) (
  input  logic                  i_clk,
  input  logic                  i_rst,

  input  logic                  i_cmd_key_start,
  input  logic                  i_cmd_block_start,
  input  logic                  i_cmd_fifo_read,
  input  logic                  i_cmd_ram_write,
  input  logic [ADDR_WIDTH-1:0] i_block_addr,
  input  logic [7:0]            i_block_count,

  output logic                  o_key_start,        // -> kuz_cipher.i_key_start
  input  logic                  i_key_busy,         // <- kuz_cipher.o_key_busy
  input  logic                  i_key_ready,        // <- kuz_cipher.o_key_ready
  input  logic                  i_cipher_valid,     // <- kuz_cipher.o_valid

  output logic                  o_ram_wren,
  output logic                  o_rd_req,
  output logic [ADDR_WIDTH-1:0] o_rd_addr,
  output logic                  o_fifo_rd_en,       // -> fifo.i_rd_en
  input  logic                  i_fifo_empty,       // <- fifo.o_empty
  input  logic                  i_fifo_valid,       // <- fifo.o_valid

  output logic                  o_result_we,
  output logic                  o_st_ready,
  output logic                  o_st_busy,
  output logic                  o_st_done,
  output logic                  o_st_key_ok,
  output logic                  o_err_cmd_busy,
  output logic                  o_err_key_not_ready,
  output logic                  o_err_empty_fifo,
  output logic                  o_err_full_fifo
  );

  typedef enum logic [2:0] {
  S_IDLE      = 3'd0,
  S_KEY_GUARD = 3'd1,
  S_KEY_WAIT  = 3'd2,
  S_STREAM    = 3'd3,
  S_WAIT_ALL  = 3'd4
  } state_t;

  state_t                state;
  logic [1:0]            guard_cnt;
  logic [ADDR_WIDTH-1:0] rd_cnt;
  logic [ADDR_WIDTH:0]   res_cnt;
  logic [7:0]            stream_left;
  logic                  done_r;
  logic                  key_ok_r;

  logic streaming;
  logic accept_key;
  logic accept_blk;

  always_comb begin
    streaming  = (state == S_STREAM) || (state == S_WAIT_ALL);
    accept_key = (state == S_IDLE) && i_cmd_key_start;
    accept_blk = (state == S_IDLE) && !i_cmd_key_start && i_cmd_block_start &&
    key_ok_r && i_fifo_empty && (i_block_count != 8'd0);
  end

  always_ff @( posedge i_clk ) begin
    if(  i_rst  ) begin
      state     <= S_IDLE;
      guard_cnt <= 2'd0;
      rd_cnt    <= '0;
      res_cnt   <= '0;
      stream_left <= 8'd0;
      done_r    <= 1'b0;
      key_ok_r  <= 1'b0;
    end else begin
      case( state )
        S_IDLE: begin
          if( accept_key ) begin
            state     <= S_KEY_GUARD;
            guard_cnt <= 2'd0;
            done_r    <= 1'b0;
            key_ok_r  <= 1'b0;
          end else if( accept_blk ) begin
            state   <= S_STREAM;
            rd_cnt  <= i_block_addr;
            res_cnt <= '0;
            stream_left <= i_block_count;
            done_r  <= 1'b0;
          end
        end

        S_KEY_GUARD: begin
          guard_cnt <= guard_cnt + 2'd1;
          if( guard_cnt == 2'd2 ) begin
            state <= S_KEY_WAIT;
          end
        end

        S_KEY_WAIT: begin
          if( i_key_ready && !i_key_busy ) begin
            state    <= S_IDLE;
            key_ok_r <= 1'b1;
            done_r   <= 1'b1;
          end
        end

        S_STREAM: begin
          rd_cnt <= rd_cnt + 1'b1;
          if( i_cipher_valid ) begin
            res_cnt <= res_cnt + 1'b1;
          end
          if( stream_left == 8'd1 ) begin
            state <= S_WAIT_ALL;
          end else begin
            stream_left <= stream_left - 1'b1;
          end
        end

        S_WAIT_ALL: begin
          if( i_cipher_valid ) begin
            res_cnt <= res_cnt + 1'b1;
            if( res_cnt + 1'b1 >= i_block_count ) begin
              state  <= S_IDLE;
              done_r <= 1'b1;
            end
          end
        end

        default: begin
          state <= S_IDLE;
        end
      endcase
    end
  end

  always_comb begin
    o_key_start = accept_key;

    o_ram_wren = i_cmd_ram_write && !streaming;
    o_rd_req   = (state == S_STREAM);
    o_rd_addr  = rd_cnt;

    o_fifo_rd_en     = i_cmd_fifo_read && !i_fifo_empty;
    o_err_empty_fifo = i_cmd_fifo_read &&  i_fifo_empty;
    o_result_we      = i_fifo_valid;

    o_st_busy   = (state != S_IDLE) || accept_key || accept_blk;
    o_st_ready  = (state == S_IDLE) && !accept_key && !accept_blk;
    o_st_done   = done_r && !accept_key && !accept_blk;
    o_st_key_ok = key_ok_r && !accept_key;

    o_err_cmd_busy      = ((state != S_IDLE) && (i_cmd_key_start || i_cmd_block_start)) ||
    (streaming && i_cmd_ram_write);
    o_err_key_not_ready = (state == S_IDLE) && !i_cmd_key_start &&
    i_cmd_block_start && !key_ok_r;
    o_err_full_fifo     = (state == S_IDLE) && !i_cmd_key_start &&
    i_cmd_block_start && key_ok_r && !i_fifo_empty;
  end

endmodule
