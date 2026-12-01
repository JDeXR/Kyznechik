// ============================================================================
// kyznechik_regs_v6_wrapper.sv  --  обёртка над регистровым блоком kuznechik_regs
//                                   (PeakRDL, карта регистров v6, шина Avalon-MM,
//                                    rst - active high, синхронный)
//
// Отличия от обёртки v5: команда RAM_WRITE и регистр адреса RAM_ADDR.
//
// Из регистров наружу (hwif_out):
//   o_soft_reset        RESET.SOFT_RESET
//   o_cmd_key_start     START.KEY_START   (импульс 1 такт)
//   o_cmd_block_start   START.BLOCK_START (импульс 1 такт, запуск потока 128 блоков)
//   o_cmd_fifo_read     START.FIFO_READ   (импульс 1 такт)
//   o_cmd_ram_write     START.RAM_WRITE   (импульс 1 такт, запись TEXT в RAM[o_ram_addr])
//   o_ram_addr[6:0]     RAM_ADDR.VALUE
//   o_key[255:0]        {KEY[7]..KEY[0]}  (KEY[0] - младшее слово)
//   o_text[127:0]       {TEXT3..TEXT0}    (TEXT0 - младшее слово)
//
// Снаружи в регистры (hwif_in):
//   i_ready, i_busy, i_done, i_key_ready   -> STATUS.READY/BUSY/DONE/KEY_READY
//   i_fifo_empty, i_fifo_full              -> STATUS.FIFO_EMPTY/FIFO_FULL
//   i_err_*                                -> ERROR.* (импульс 1 такт ставит
//                                             липкий флаг; ПО сбрасывает записью 1)
//   i_result[127:0], i_result_we           -> RESULT0..RESULT3 (RESULT0 - младшее)
//   VERSION_VAL (параметр)                 -> VERSION.VALUE
//   STATUS.ERR_ANY формируется здесь: ИЛИ текущих значений четырёх флагов ERROR.
//
// Порядок компиляции: kuznechik_regs_pkg.sv, avalon_mm_intf.sv,
//                     kuznechik_regs.sv, затем этот файл.
//
// В проекте должна быть только ОДНА обёртка с именем kuznechik_regs_wrapper:
// файлы обёрток v3, v4_1 и v5 из проекта убрать.
// ============================================================================
module kuznechik_regs_wrapper #(
    parameter [31:0] VERSION_VAL = 32'h0001_0000
) (
    input  logic         clk,
    input  logic         rst,                  // active high (сброс регистров)

    avalon_mm_intf.agent s_avalon,             // шина Avalon-MM со стороны Nios

    // ---- из регистров к ядру и управлению ----
    output logic         o_soft_reset,
    output logic         o_cmd_key_start,
    output logic         o_cmd_block_start,
    output logic         o_cmd_fifo_read,
    output logic         o_cmd_ram_write,
    output logic [6:0]   o_ram_addr,
    output logic [255:0] o_key,
    output logic [127:0] o_text,

    // ---- от ядра и управления в регистры ----
    input  logic         i_ready,
    input  logic         i_busy,
    input  logic         i_done,
    input  logic         i_key_ready,
    input  logic         i_fifo_empty,
    input  logic         i_fifo_full,
    input  logic         i_err_cmd_busy,       // импульсы 1 такт
    input  logic         i_err_key_not_ready,
    input  logic         i_err_empty_fifo,
    input  logic         i_err_full_fifo,
    input  logic [127:0] i_result,
    input  logic         i_result_we
);

    kuznechik_regs_pkg::kuznechik_regs__in_t  hwif_in;
    kuznechik_regs_pkg::kuznechik_regs__out_t hwif_out;

    // ------------------------------------------------------------------------
    // Регистровый блок
    // ------------------------------------------------------------------------
    kuznechik_regs kuznechik_regs_inst (
        .clk      (clk),
        .rst      (rst),
        .avalon   (s_avalon),
        .hwif_in  (hwif_in),
        .hwif_out (hwif_out)
    );

    // ------------------------------------------------------------------------
    // hwif_out -> наружу
    // ------------------------------------------------------------------------
    assign o_soft_reset      = hwif_out.RESET.SOFT_RESET.value;
    assign o_cmd_key_start   = hwif_out.START.KEY_START.value;
    assign o_cmd_block_start = hwif_out.START.BLOCK_START.value;
    assign o_cmd_fifo_read   = hwif_out.START.FIFO_READ.value;
    assign o_cmd_ram_write   = hwif_out.START.RAM_WRITE.value;
    assign o_ram_addr        = hwif_out.RAM_ADDR.VALUE.value;

    assign o_key = {
        hwif_out.KEY[7].VALUE.value,
        hwif_out.KEY[6].VALUE.value,
        hwif_out.KEY[5].VALUE.value,
        hwif_out.KEY[4].VALUE.value,
        hwif_out.KEY[3].VALUE.value,
        hwif_out.KEY[2].VALUE.value,
        hwif_out.KEY[1].VALUE.value,
        hwif_out.KEY[0].VALUE.value
    };

    assign o_text = {
        hwif_out.TEXT3.VALUE.value,
        hwif_out.TEXT2.VALUE.value,
        hwif_out.TEXT1.VALUE.value,
        hwif_out.TEXT0.VALUE.value
    };

    // ------------------------------------------------------------------------
    // Снаружи -> hwif_in
    // ------------------------------------------------------------------------
    assign hwif_in.VERSION.VALUE.next = VERSION_VAL;

    assign hwif_in.STATUS.READY.next      = i_ready;
    assign hwif_in.STATUS.BUSY.next       = i_busy;
    assign hwif_in.STATUS.DONE.next       = i_done;
    assign hwif_in.STATUS.KEY_READY.next  = i_key_ready;
    assign hwif_in.STATUS.FIFO_EMPTY.next = i_fifo_empty;
    assign hwif_in.STATUS.FIFO_FULL.next  = i_fifo_full;
    assign hwif_in.STATUS.ERR_ANY.next    = hwif_out.ERROR.CMD_WHILE_BUSY.value |
                                            hwif_out.ERROR.KEY_NOT_READY.value |
                                            hwif_out.ERROR.EMPTY_FIFO.value    |
                                            hwif_out.ERROR.FULL_FIFO.value;

    // Липкие флаги: импульс ошибки ставит флаг (next = 1, we = импульс)
    assign hwif_in.ERROR.CMD_WHILE_BUSY.next = 1'b1;
    assign hwif_in.ERROR.CMD_WHILE_BUSY.we   = i_err_cmd_busy;
    assign hwif_in.ERROR.KEY_NOT_READY.next  = 1'b1;
    assign hwif_in.ERROR.KEY_NOT_READY.we    = i_err_key_not_ready;
    assign hwif_in.ERROR.EMPTY_FIFO.next     = 1'b1;
    assign hwif_in.ERROR.EMPTY_FIFO.we       = i_err_empty_fifo;
    assign hwif_in.ERROR.FULL_FIFO.next      = 1'b1;
    assign hwif_in.ERROR.FULL_FIFO.we        = i_err_full_fifo;

    // Результат: 128 бит -> четыре 32-битных регистра, запись по общему we
    assign hwif_in.RESULT0.VALUE.next = i_result[ 31:  0];
    assign hwif_in.RESULT1.VALUE.next = i_result[ 63: 32];
    assign hwif_in.RESULT2.VALUE.next = i_result[ 95: 64];
    assign hwif_in.RESULT3.VALUE.next = i_result[127: 96];

    assign hwif_in.RESULT0.VALUE.we = i_result_we;
    assign hwif_in.RESULT1.VALUE.we = i_result_we;
    assign hwif_in.RESULT2.VALUE.we = i_result_we;
    assign hwif_in.RESULT3.VALUE.we = i_result_we;

endmodule
