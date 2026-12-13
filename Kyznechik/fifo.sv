module fifo #(
  parameter int DATA_WIDTH  = 44,
  parameter int MEM_DEPTH   = 32,
  parameter int ADDR_WIDTH  = 5
  ) (
  input  logic                    i_clk,
  input  logic                    i_rst,

  input  logic                    i_wr_en,
  input  logic signed [DATA_WIDTH-1:0] i_data,

  input  logic                    i_rd_en,

  output logic signed [DATA_WIDTH-1:0] o_data,
  output logic                    o_valid,

  output logic                    o_empty,
  output logic                    o_full
  );

  logic signed [DATA_WIDTH-1:0] fifo_mem [0:MEM_DEPTH-1];

  logic [ADDR_WIDTH-1:0] wr_ptr;
  logic [ADDR_WIDTH-1:0] rd_ptr;
  logic [ADDR_WIDTH:0]   fifo_count;

  assign o_empty = (fifo_count == 0);
  assign o_full  = (fifo_count == MEM_DEPTH);

  always_ff @( posedge i_clk or posedge i_rst ) begin
    if( i_rst ) begin
      fifo_count <= '0;
    end else begin
      case( {i_wr_en && !o_full, i_rd_en && !o_empty} )
        2'b10: fifo_count <= fifo_count + 1'b1;
        2'b01: fifo_count <= fifo_count - 1'b1;
        default: ;
      endcase
    end
  end

  always_ff @( posedge i_clk or posedge i_rst ) begin
    if( i_rst ) begin
      wr_ptr  <= '0;
      rd_ptr  <= '0;
      o_data  <= '0;
      o_valid <= 1'b0;
    end else begin
      if( i_wr_en && !o_full ) begin
        fifo_mem[wr_ptr] <= i_data;
        wr_ptr           <= wr_ptr + 1'b1;
      end

      if( i_rd_en && !o_empty ) begin
        o_data  <= fifo_mem[rd_ptr];
        rd_ptr  <= rd_ptr + 1'b1;
        o_valid <= 1'b1;
      end else begin
        o_valid <= 1'b0;
      end
    end
  end

endmodule