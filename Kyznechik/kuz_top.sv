//                    |                  |
//                    <-------- STATUS / ERROR <---- kuz_ctrl_mem
//   avalon_mm_intf.sv, kuznechik_regs_v7.sv, kyznechik_regs_v7_wrapper.sv,
//   ram.sv, fifo.sv, shrg_delay.sv, kuz_ctrl_mem.sv, kuz_top.sv
module kuz_top #(
  parameter [31:0] VERSION_VAL = 32'h0001_0000
  ) (

  input  logic         i_clk,
  input  logic         i_rst,

  input  logic         i_avalon_read, 
  input  logic         i_avalon_write, 
  input  logic [15:0]  i_avalon_address, 
  input  logic [31:0]  i_avalon_writedata, 
  input  logic [3:0]   i_avalon_byteenable,

  output logic         o_avalon_waitrequest, 
  output logic         o_avalon_readdatavalid, 
  output logic         o_avalon_writeresponsevalid, 
  output logic [31:0]  o_avalon_readdata, 
  output logic [1:0]   o_avalon_respons

  );

  avalon_mm_intf #(.DATA_WIDTH(32), .ADDR_WIDTH(16)) avalon_if();
    
  assign avalon_if.read         = i_avalon_read;
  assign avalon_if.write        = i_avalon_write;
  assign avalon_if.address      = i_avalon_address;
  assign avalon_if.writedata    = i_avalon_writedata;
  assign avalon_if.byteenable   = i_avalon_byteenable;
  
assign o_avalon_waitrequest        = avalon_if.waitrequest;
assign o_avalon_readdatavalid      = avalon_if.readdatavalid;
assign o_avalon_writeresponsevalid = avalon_if.writeresponsevalid;
assign o_avalon_readdata           = avalon_if.readdata;
assign o_avalon_respons            = avalon_if.response;


  
  localparam int MEM_DEPTH  = 128;
  localparam int ADDR_WIDTH = 7;

  logic rst_hw_s1;
  logic rst_hw_s2;
  logic rst_regs;
  logic soft_reset;
  logic rst_core;

  always_ff @( posedge i_clk ) begin
    rst_hw_s1 <= i_rst;
    rst_hw_s2 <= rst_hw_s1;
  end

  assign rst_regs = rst_hw_s2;

  always_ff @( posedge i_clk ) begin
    rst_core <= rst_hw_s2 || soft_reset;
  end

  logic [255:0]          key;
  logic [127:0]          text;
  logic [ADDR_WIDTH-1:0] ram_addr_reg;
  logic [ADDR_WIDTH-1:0] block_addr_reg;
  logic [7:0]            block_count_reg;
  logic                  cmd_key_start;
  logic                  cmd_block_start;
  logic                  cmd_fifo_read;
  logic                  cmd_ram_write;
  logic                  st_ready;
  logic                  ready;
  logic                  busy;
  logic                  done;
  logic                  key_ok;
  logic                  err_cmd_busy;
  logic                  err_key_not_ready;
  logic                  err_empty_fifo;
  logic                  err_full_fifo;
  logic                  result_we;

  logic                  key_start;
  logic                  key_busy;
  logic                  key_ready;
  logic                  ram_wren;
  logic                  rd_req;
  logic [ADDR_WIDTH-1:0] rd_addr;
  logic                  ram_valid;
  logic [127:0]          ram_q;
  logic                  cipher_valid;
  logic [127:0]          cipher_data;
  logic                  fifo_rd_en;
  logic                  fifo_empty;
  logic                  fifo_full;
  logic                  fifo_valid;
  logic [127:0]          fifo_data;

  assign ready = st_ready && !rst_core;


  kuznechik_regs_v8_wrapper #(
  .VERSION_VAL (VERSION_VAL)
  ) regs_wrapper_inst (
  .i_clk               ( i_clk ),
  .i_rst               ( rst_regs ),
  .i_avalon            (avalon_if),
  .o_soft_reset        (soft_reset),
  .o_cmd_key_start     (cmd_key_start),
  .o_cmd_block_start   (cmd_block_start),
  .o_cmd_fifo_read     (cmd_fifo_read),
  .o_cmd_ram_write     (cmd_ram_write),
  .o_ram_addr          (ram_addr_reg),
  .o_block_addr        (block_addr_reg),
  .o_block_count       (block_count_reg),
  .o_key               (key),
  .o_text              (text),
  .i_ready             (ready),
  .i_busy              (busy),
  .i_done              (done),
  .i_key_ready         (key_ok),
  .i_fifo_empty        (fifo_empty),
  .i_fifo_full         (fifo_full),
  .i_err_cmd_busy      (err_cmd_busy),
  .i_err_key_not_ready (err_key_not_ready),
  .i_err_empty_fifo    (err_empty_fifo),
  .i_err_full_fifo     (err_full_fifo),
  .i_result            (fifo_data),
  .i_result_we         (result_we)
  );

  kuz_ctrl_mem #(
  .ADDR_WIDTH (ADDR_WIDTH)
  ) ctrl_inst (
  .i_clk               (i_clk),
  .i_rst               (rst_core),
  .i_cmd_key_start     (cmd_key_start),
  .i_cmd_block_start   (cmd_block_start),
  .i_cmd_fifo_read     (cmd_fifo_read),
  .i_cmd_ram_write     (cmd_ram_write),
  .i_block_addr        (block_addr_reg),
  .i_block_count       (block_count_reg),
  .o_key_start         (key_start),
  .i_key_busy          (key_busy),
  .i_key_ready         (key_ready),
  .i_cipher_valid      (cipher_valid),
  .o_ram_wren          (ram_wren),
  .o_rd_req            (rd_req),
  .o_rd_addr           (rd_addr),
  .o_fifo_rd_en        (fifo_rd_en),
  .i_fifo_empty        (fifo_empty),
  .i_fifo_valid        (fifo_valid),
  .o_result_we         (result_we),
  .o_st_ready          (st_ready),
  .o_st_busy           (busy),
  .o_st_done           (done),
  .o_st_key_ok         (key_ok),
  .o_err_cmd_busy      (err_cmd_busy),
  .o_err_key_not_ready (err_key_not_ready),
  .o_err_empty_fifo    (err_empty_fifo),
  .o_err_full_fifo     (err_full_fifo)
  );

  ram #(
  .DATA_WIDTH (128),
  .MEM_DEPTH  (MEM_DEPTH),
  .ADDR_WIDTH (ADDR_WIDTH)
  ) ram_inst (
  .i_clk    (i_clk),
  .i_addr_a (ram_addr_reg),
  .i_data_a (text),
  .i_wren_a (ram_wren),
  .o_q_a    (),
  .i_addr_b (rd_addr),
  .i_data_b (128'd0),
  .i_wren_b (1'b0),
  .o_q_b    (ram_q)
  );

  shrg_delay #(
  .WIDTH (1),
  .DELAY (2)
  ) delay_valid_inst (
  .i_clk  (i_clk),
  .i_rst  (rst_core),
  .i_data (rd_req),
  .o_data (ram_valid)
  );

  kuz_cipher cipher_inst (
  .i_clk       (i_clk),
  .i_rst     (rst_core),
  .i_key_start (key_start),
  .i_key       (key),
  .o_key_busy  (key_busy),
  .o_key_ready (key_ready),
  .i_valid     (ram_valid),
  .state_in    (ram_q),
  .o_valid     (cipher_valid),
  .state_out   (cipher_data)
  );

  fifo #(
  .DATA_WIDTH (128),
  .MEM_DEPTH  (MEM_DEPTH),
  .ADDR_WIDTH (ADDR_WIDTH)
  ) fifo_inst (
  .i_clk   (i_clk),
  .i_rst   (rst_core),
  .i_wr_en (cipher_valid),
  .i_data  (cipher_data),
  .i_rd_en (fifo_rd_en),
  .o_data  (fifo_data),
  .o_valid (fifo_valid),
  .o_empty (fifo_empty),
  .o_full  (fifo_full)
  );

endmodule
