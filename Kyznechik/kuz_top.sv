// ============================================================================
// kuz_top.sv (v6)  --  верхний уровень IP-блока "Кузнечик"
//
//   Avalon-MM --> kuznechik_regs_wrapper (PeakRDL, карта v6)
//                    | TEXT0..3 + RAM_ADDR + RAM_WRITE --> RAM 128 x 128 бит (порт A)
//                    |                                        | порт B: поток 0..127,
//                    |                                        | латентность 2 такта
//                    | KEY[0..7] --> kuz_cipher <-------------+  (блок в такт)
//                    |                  |
//                    |                  +--> FIFO 128 x 128 бит (запись в такт)
//                    <-------- RESULT0..3 <-----+  (по одному слову командой FIFO_READ)
//                    <-------- STATUS / ERROR <---- kuz_ctrl_mem
//
// Сбросы (по замечанию преподавателя):
//   1. аппаратный i_rst_n (кнопка, active low): синхронизируется двумя
//      триггерами; сбрасывает регистровое пространство и всё остальное;
//   2. программный RESET.SOFT_RESET: вместе с аппаратным (ИЛИ) сбрасывает
//      ТОЛЬКО логику управления: FSM, конвейер valid ядра, указатели FIFO,
//      линию задержки. Регистры данных, RAM и данные конвейера не сбрасываются.
//   Объединённый сброс rst_core регистровый (без глитчей), т.к. FIFO и
//   shrg_delay имеют асинхронный сброс.
//
// ПОРЯДОК ДЛЯ ПО И ТЕСТБЕНЧА: регистры не имеют reset-значений, поэтому после
// включения SOFT_RESET и флаги ERROR не определены (X в симуляции):
//   1. RESET.SOFT_RESET = 1, затем 0;
//   2. ERROR <- 4'hF (очистка флагов записью 1);
//   3. KEY[0..7], START.KEY_START, ждать STATUS.KEY_READY;
//   4. 128 раз: TEXT0..3, RAM_ADDR, START.RAM_WRITE;
//   5. START.BLOCK_START, ждать STATUS.DONE (FIFO_FULL = 1);
//   6. 128 раз: START.FIFO_READ, через 2+ такта читать RESULT0..3.
//   Команду BLOCK_START допустимо подавать только при пустом FIFO.
//
// RAM и FIFO берутся из прошлого семестра без изменений: 128 слов по 128 бит
// (MEM_DEPTH = 128, ADDR_WIDTH = 7). memfile.dat (128 строк по 32 hex-нуля)
// должен лежать в рабочей папке симуляции и в папке проекта Quartus.
//
// Порядок компиляции: kuz_tables_pkg.sv и файлы ядра, kuznechik_regs_pkg.sv,
//   avalon_mm_intf.sv, kuznechik_regs.sv, kyznechik_regs_v6_wrapper.sv,
//   ram.sv, fifo.sv, shrg_delay.sv, kuz_ctrl_mem.sv, kuz_top.sv
// ============================================================================
module kuz_top #(
    parameter [31:0] VERSION_VAL = 32'h0001_0000
) (
    input  logic         i_clk,
    input  logic         i_rst_n,        // аппаратный сброс, active low

    avalon_mm_intf.agent s_avalon,       // шина Avalon-MM (Nios / тестбенч)

    output logic         o_fifo_empty,   // для светодиодов и отладки
    output logic         o_fifo_full
);

    localparam int MEM_DEPTH  = 128;     // слов в RAM и в FIFO
    localparam int ADDR_WIDTH = 7;       // log2(MEM_DEPTH); совпадает с o_ram_addr обёртки

    // ------------------------------------------------------------------------
    // Сбросы
    // ------------------------------------------------------------------------
    logic rst_hw_n_s1;
    logic rst_hw_n_s2;
    logic rst_regs;        // active high -> регистровое пространство
    logic soft_reset;      // из регистра RESET
    logic rst_core;        // active high: логика управления
    logic rst_core_n;

    always_ff @(posedge i_clk) begin
        rst_hw_n_s1 <= i_rst_n;
        rst_hw_n_s2 <= rst_hw_n_s1;
    end

    assign rst_regs = ~rst_hw_n_s2;

    always_ff @(posedge i_clk) begin
        rst_core <= ~rst_hw_n_s2 | soft_reset;
    end

    assign rst_core_n = ~rst_core;

    // ------------------------------------------------------------------------
    // Сигналы
    // ------------------------------------------------------------------------
    // регистры <-> управление
    logic [255:0]          key;
    logic [127:0]          text;
    logic [ADDR_WIDTH-1:0] ram_addr_reg;   // RAM_ADDR из регистра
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

    // управление <-> RAM, ядро, FIFO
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

    assign ready = st_ready & rst_core_n;    // READY = не в сбросе и не занят

    assign o_fifo_empty = fifo_empty;
    assign o_fifo_full  = fifo_full;

    // ------------------------------------------------------------------------
    // Регистровое пространство
    // ------------------------------------------------------------------------
    kuznechik_regs_wrapper #(
        .VERSION_VAL (VERSION_VAL)
    ) regs_wrapper_inst (
        .clk                 (i_clk),
        .rst                 (rst_regs),
        .s_avalon            (s_avalon),
        .o_soft_reset        (soft_reset),
        .o_cmd_key_start     (cmd_key_start),
        .o_cmd_block_start   (cmd_block_start),
        .o_cmd_fifo_read     (cmd_fifo_read),
        .o_cmd_ram_write     (cmd_ram_write),
        .o_ram_addr          (ram_addr_reg),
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

    // ------------------------------------------------------------------------
    // Управление
    // ------------------------------------------------------------------------
    kuz_ctrl_mem #(
        .ADDR_WIDTH (ADDR_WIDTH)
    ) ctrl_inst (
        .i_clk               (i_clk),
        .i_rst_n             (rst_core_n),
        .i_cmd_key_start     (cmd_key_start),
        .i_cmd_block_start   (cmd_block_start),
        .i_cmd_fifo_read     (cmd_fifo_read),
        .i_cmd_ram_write     (cmd_ram_write),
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

    // ------------------------------------------------------------------------
    // RAM 128 x 128: порт A пишет TEXT по адресу RAM_ADDR, порт B читает потоком
    // (латентность 2 такта)
    // ------------------------------------------------------------------------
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

    // Флаг валидности данных RAM: запрос чтения, задержанный на 2 такта
    shrg_delay #(
        .WIDTH (1),
        .DELAY (2)
    ) delay_valid_inst (
        .i_clk  (i_clk),
        .i_rst  (rst_core),
        .i_data (rd_req),
        .o_data (ram_valid)
    );

    // ------------------------------------------------------------------------
    // Ядро шифрования (принимает блок каждый такт, латентность 18 тактов)
    // ------------------------------------------------------------------------
    kuz_cipher cipher_inst (
        .i_clk       (i_clk),
        .i_rst_n     (rst_core_n),
        .i_key_start (key_start),
        .i_key       (key),
        .o_key_busy  (key_busy),
        .o_key_ready (key_ready),
        .i_valid     (ram_valid),
        .state_in    (ram_q),
        .o_valid     (cipher_valid),
        .state_out   (cipher_data)
    );

    // ------------------------------------------------------------------------
    // FIFO 128 x 128: результаты ядра пишутся потоком, извлечение по FIFO_READ
    // ------------------------------------------------------------------------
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
