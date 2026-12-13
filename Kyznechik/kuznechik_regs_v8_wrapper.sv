import kuznechik_regs_v8_pkg::*;
module kuznechik_regs_v8_wrapper #(
    parameter logic [31:0] VERSION_VAL = 32'h0001_0000
) (
    input  logic          i_clk,
    input  logic          i_rst,
    avalon_mm_intf.agent  i_avalon,
    output logic          o_soft_reset,
    output logic          o_cmd_key_start,
    output logic          o_cmd_block_start,
    output logic          o_cmd_fifo_read,
    output logic          o_cmd_ram_write,
    output logic [6:0]    o_ram_addr,
    output logic [6:0]    o_block_addr,
    output logic [7:0]    o_block_count,
    output logic [255:0]  o_key,
    output logic [127:0]  o_text,
    input  logic          i_ready,
    input  logic          i_busy,
    input  logic          i_done,
    input  logic          i_key_ready,
    input  logic          i_fifo_empty,
    input  logic          i_fifo_full,
    input  logic          i_err_cmd_busy,
    input  logic          i_err_key_not_ready,
    input  logic          i_err_empty_fifo,
    input  logic          i_err_full_fifo,
    input  logic [127:0]  i_result,
    input  logic          i_result_we
);

kuznechik_regs_v8_pkg::kuznechik_regs_v8__out_t hwif_out;
kuznechik_regs_v8_pkg::kuznechik_regs_v8__in_t  hwif_in;

kuznechik_regs_v8 kuznechik_regs_v8_inst (
    .clk     (i_clk),
    .rst     (i_rst),
    .avalon  (i_avalon),
    .hwif_in (hwif_in),
    .hwif_out(hwif_out)
);

assign hwif_in.VERSION.version.next = VERSION_VAL;

assign hwif_in.STATUS.ready.next      = i_ready;
assign hwif_in.STATUS.busy.next       = i_busy;
assign hwif_in.STATUS.done.next       = i_done;
assign hwif_in.STATUS.key_ready.next  = i_key_ready;
assign hwif_in.STATUS.fifo_empty.next = i_fifo_empty;
assign hwif_in.STATUS.fifo_full.next  = i_fifo_full;
assign hwif_in.STATUS.error.next      = hwif_out.ERROR_FLAGS.err_cmd_busy.value      |
                                        hwif_out.ERROR_FLAGS.err_key_not_ready.value |
                                        hwif_out.ERROR_FLAGS.err_empty_fifo.value    |
                                        hwif_out.ERROR_FLAGS.err_full_fifo.value;

assign hwif_in.ERROR_FLAGS.err_cmd_busy.hwset      = i_err_cmd_busy;
assign hwif_in.ERROR_FLAGS.err_key_not_ready.hwset = i_err_key_not_ready;
assign hwif_in.ERROR_FLAGS.err_empty_fifo.hwset    = i_err_empty_fifo;
assign hwif_in.ERROR_FLAGS.err_full_fifo.hwset     = i_err_full_fifo;

assign hwif_in.RESULT0.data.next = i_result[31:0];
assign hwif_in.RESULT1.data.next = i_result[63:32];
assign hwif_in.RESULT2.data.next = i_result[95:64];
assign hwif_in.RESULT3.data.next = i_result[127:96];

assign hwif_in.RESULT0.data.we   = i_result_we;
assign hwif_in.RESULT1.data.we   = i_result_we;
assign hwif_in.RESULT2.data.we   = i_result_we;
assign hwif_in.RESULT3.data.we   = i_result_we;

assign o_soft_reset      = hwif_out.CTRL.soft_reset.value;
assign o_cmd_key_start   = hwif_out.CMD.cmd_key_start.value;
assign o_cmd_block_start = hwif_out.CMD.cmd_block_start.value;
assign o_cmd_fifo_read   = hwif_out.CMD.cmd_fifo_read.value;
assign o_cmd_ram_write   = hwif_out.CMD.cmd_ram_write.value;
assign o_ram_addr        = hwif_out.RAM_ADDR.addr.value;
assign o_block_addr      = hwif_out.BLOCK_ADDR.addr.value;
assign o_block_count     = hwif_out.BLOCK_COUNT.count.value;

assign o_key = { hwif_out.KEY7.data.value, hwif_out.KEY6.data.value,
                 hwif_out.KEY5.data.value, hwif_out.KEY4.data.value,
                 hwif_out.KEY3.data.value, hwif_out.KEY2.data.value,
                 hwif_out.KEY1.data.value, hwif_out.KEY0.data.value };

assign o_text = { hwif_out.TEXT3.data.value, hwif_out.TEXT2.data.value,
                  hwif_out.TEXT1.data.value, hwif_out.TEXT0.data.value };

endmodule
