// ============================================================================
// kuz_ctrl_mem.sv (v6)  --  управление потоком
//                           RAM (128 x 128 бит) -> kuz_cipher -> FIFO (128 x 128 бит)
//
// Команды приходят из регистров импульсом 1 такт:
//   KEY_START   : запустить расчёт раундовых ключей (около 96 тактов)
//   RAM_WRITE   : записать TEXT0..3 в RAM[RAM_ADDR] (o_ram_wren). Допустима
//                 везде, кроме времени потока (иначе CMD_WHILE_BUSY).
//   BLOCK_START : запустить ПОТОК: адреса RAM 0..127 читаются подряд, по одному
//                 в такт (o_rd_req + o_rd_addr). Принимается только в IDLE при
//                 key_ok = 1 и ПУСТОМ FIFO.
//   FIFO_READ   : извлечь слово из FIFO в RESULT0..3. Допустима в любом
//                 состоянии (в том числе во время потока).
//   Одновременно KEY_START и BLOCK_START: выполняется KEY_START.
//
// Поток (c0 - такт, в котором приходит принятый импульс BLOCK_START):
//   S_STREAM   : c0+1 ... c0+128. Каждый такт o_rd_req = 1, o_rd_addr = 0..127.
//                Топ задерживает o_rd_req на 2 такта (латентность RAM) и подаёт
//                как i_valid на kuz_cipher: на ядро блоки идут по одному в такт.
//   S_WAIT_ALL : ждём остальные результаты. Первый kuz_cipher.o_valid приходит
//                через 18 тактов после первого i_valid, затем по одному в такт;
//                топ пишет каждый результат в FIFO в тот же такт.
//   128-й результат: возврат в IDLE, DONE = 1, FIFO заполнен (FIFO_FULL = 1).
//
// Чтение FIFO (не зависит от автомата):
//   FIFO_READ и FIFO не пуст : o_fifo_rd_en = 1; через такт fifo.o_valid = 1,
//                              o_result_we = 1, RESULT обновляется.
//   FIFO_READ и FIFO пуст    : o_err_empty_fifo, RESULT не меняется.
//
// Защита от переполнения: BLOCK_START принимается только при пустом FIFO, а
// поток даёт ровно 128 результатов = глубина FIFO, поэтому потерь нет.
//
// Окно устаревшего STATUS закрыто: выходы o_st_* уже учитывают принятую в этом
// такте команду (accept_key / accept_blk), поэтому чтение STATUS в такте
// импульса команды даёт правильное значение.
//
// Расчёт ключей: после o_key_start ждём 3 такта (S_KEY_GUARD), затем ждём
// o_key_ready = 1 при o_key_busy = 0. Флаг key_ok = 1 только после этого;
// сбрасывается новой командой KEY_START и сбросом.
//
// Приоритет ошибок при BLOCK_START в IDLE: сначала KEY_NOT_READY, затем FULL_FIFO.
//
// Сброс: синхронный, active low (i_rst_n). Это сброс ЛОГИКИ УПРАВЛЕНИЯ, данные
// (RAM, RESULT) он не затрагивает.
// ============================================================================
module kuz_ctrl_mem #(
    parameter int ADDR_WIDTH = 7                // 2**ADDR_WIDTH блоков за поток
) (
    input  logic                  i_clk,
    input  logic                  i_rst_n,

    // команды из регистров (импульсы 1 такт)
    input  logic                  i_cmd_key_start,
    input  logic                  i_cmd_block_start,
    input  logic                  i_cmd_fifo_read,
    input  logic                  i_cmd_ram_write,

    // ядро шифрования
    output logic                  o_key_start,        // -> kuz_cipher.i_key_start
    input  logic                  i_key_busy,         // <- kuz_cipher.o_key_busy
    input  logic                  i_key_ready,        // <- kuz_cipher.o_key_ready
    input  logic                  i_cipher_valid,     // <- kuz_cipher.o_valid

    // RAM и FIFO
    output logic                  o_ram_wren,         // запись TEXT в RAM (порт A)
    output logic                  o_rd_req,           // запрос чтения RAM (порт B), каждый такт потока
    output logic [ADDR_WIDTH-1:0] o_rd_addr,          // адрес чтения RAM (порт B)
    output logic                  o_fifo_rd_en,       // -> fifo.i_rd_en
    input  logic                  i_fifo_empty,       // <- fifo.o_empty
    input  logic                  i_fifo_valid,       // <- fifo.o_valid

    // в регистры
    output logic                  o_result_we,        // запись fifo.o_data в RESULT0..3
    output logic                  o_st_ready,         // STATUS без устаревшего окна
    output logic                  o_st_busy,
    output logic                  o_st_done,
    output logic                  o_st_key_ok,
    output logic                  o_err_cmd_busy,
    output logic                  o_err_key_not_ready,
    output logic                  o_err_empty_fifo,
    output logic                  o_err_full_fifo
);

    localparam int N_BLOCKS = 1 << ADDR_WIDTH;

    typedef enum logic [2:0] {
        S_IDLE      = 3'd0,
        S_KEY_GUARD = 3'd1,
        S_KEY_WAIT  = 3'd2,
        S_STREAM    = 3'd3,
        S_WAIT_ALL  = 3'd4
    } state_t;

    state_t                state;
    logic [1:0]            guard_cnt;
    logic [ADDR_WIDTH-1:0] rd_cnt;        // адрес чтения RAM
    logic [ADDR_WIDTH:0]   res_cnt;       // сколько результатов уже вышло из ядра
    logic                  done_r;
    logic                  key_ok_r;

    logic streaming;
    logic accept_key;
    logic accept_blk;

    // ------------------------------------------------------------------------
    // Условия принятия команд
    // ------------------------------------------------------------------------
    always_comb begin
        streaming  = (state == S_STREAM) || (state == S_WAIT_ALL);
        accept_key = (state == S_IDLE) && i_cmd_key_start;
        accept_blk = (state == S_IDLE) && !i_cmd_key_start && i_cmd_block_start &&
                     key_ok_r && i_fifo_empty;
    end

    // ------------------------------------------------------------------------
    // Автомат
    // ------------------------------------------------------------------------
    always_ff @(posedge i_clk) begin
        if (!i_rst_n) begin
            state     <= S_IDLE;
            guard_cnt <= 2'd0;
            rd_cnt    <= '0;
            res_cnt   <= '0;
            done_r    <= 1'b0;
            key_ok_r  <= 1'b0;
        end else begin
            case (state)
                S_IDLE: begin
                    if (accept_key) begin
                        state     <= S_KEY_GUARD;
                        guard_cnt <= 2'd0;
                        done_r    <= 1'b0;
                        key_ok_r  <= 1'b0;
                    end else if (accept_blk) begin
                        state   <= S_STREAM;
                        rd_cnt  <= '0;
                        res_cnt <= '0;
                        done_r  <= 1'b0;
                    end
                end

                S_KEY_GUARD: begin
                    guard_cnt <= guard_cnt + 2'd1;
                    if (guard_cnt == 2'd2) begin
                        state <= S_KEY_WAIT;
                    end
                end

                S_KEY_WAIT: begin
                    if (i_key_ready && !i_key_busy) begin
                        state    <= S_IDLE;
                        key_ok_r <= 1'b1;
                        done_r   <= 1'b1;
                    end
                end

                S_STREAM: begin
                    rd_cnt <= rd_cnt + 1'b1;
                    if (i_cipher_valid) begin
                        res_cnt <= res_cnt + 1'b1;
                    end
                    if (rd_cnt == N_BLOCKS - 1) begin
                        state <= S_WAIT_ALL;
                    end
                end

                S_WAIT_ALL: begin
                    if (i_cipher_valid) begin
                        res_cnt <= res_cnt + 1'b1;
                        if (res_cnt == N_BLOCKS - 1) begin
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

    // ------------------------------------------------------------------------
    // Выходы
    // ------------------------------------------------------------------------
    always_comb begin
        o_key_start = accept_key;

        // RAM: запись по команде (не во время потока), чтение потоком
        o_ram_wren = i_cmd_ram_write && !streaming;
        o_rd_req   = (state == S_STREAM);
        o_rd_addr  = rd_cnt;

        // Чтение FIFO по команде FIFO_READ
        o_fifo_rd_en     = i_cmd_fifo_read && !i_fifo_empty;
        o_err_empty_fifo = i_cmd_fifo_read &&  i_fifo_empty;
        o_result_we      = i_fifo_valid;

        // STATUS: принятая команда видна в том же такте, что и её импульс
        o_st_busy   = (state != S_IDLE) || accept_key || accept_blk;
        o_st_ready  = (state == S_IDLE) && !accept_key && !accept_blk;
        o_st_done   = done_r && !accept_key && !accept_blk;
        o_st_key_ok = key_ok_r && !accept_key;

        // Ошибки (импульсы 1 такт)
        o_err_cmd_busy      = ((state != S_IDLE) && (i_cmd_key_start || i_cmd_block_start)) ||
                              (streaming && i_cmd_ram_write);
        o_err_key_not_ready = (state == S_IDLE) && !i_cmd_key_start &&
                              i_cmd_block_start && !key_ok_r;
        o_err_full_fifo     = (state == S_IDLE) && !i_cmd_key_start &&
                              i_cmd_block_start && key_ok_r && !i_fifo_empty;
    end

endmodule
