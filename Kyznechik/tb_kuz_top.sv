// ============================================================================
// tb_kuz_top.sv (v6)  --  тестбенч верхнего уровня kuz_top: ПОТОК из 128 блоков
//                         через шину Avalon-MM
//
// Сценарий соответствует требованиям преподавателя: ПО заполняет RAM
// (128 слов x 128 бит) через регистры, подаёт START, 128 блоков потоком идут
// из RAM через ядро в FIFO (128 слов x 128 бит), по окончании ставится флаг
// DONE/FIFO_FULL, после чего ПО вычитывает FIFO по шине.
//
// Тесты:
//   T0 сброс, версия, проверка файлов векторов   T5 ПОТОК 128 блоков (ключ 1)
//   T1 инициализация ПО                          T6 чтение пустого FIFO
//   T2 доступ к регистрам                        T7 смена ключа (ключ 2), RAM не перезаписывается
//   T3 расчёт ключа 1                            T8 мягкий сброс посреди потока, восстановление
//   T4 заполнение RAM 128 блоками                T9 прямой порядок ГОСТ
//
// Метки строк журнала (текст в консоли только латиницей: ModelSim 6.5b не знает UTF-8):
//   [INFO] справочно  [TEST] начало теста  [BUS ] транзакция шины  [POLL] опрос STATUS
//   [EVT ] событие внутри устройства  [LAG ] задержка STATUS  [MEAS] такты: измерено/ожидалось
//   [RAM ] заполнение RAM  [RES ] вычитывание FIFO  [SNAP] снимок сигналов
//   [DUMP] дамп регистров  [CHK ] PASS/FAIL  [WARN] неожиданности  [ERR ] ошибки TB/шины
//   [SUM ] итог
// Такты нумеруются с нуля; "cyc=N" - такт, в котором сигнал виден посередине такта
// (монитор работает по спадающему фронту clk).
//
// ПОСЛЕ ПРОГОНА: пришлите весь журнал (консоль или файл transcript).
//
// Входные блоки и все ожидаемые шифртексты записаны в порядке ГОСТ.
// ============================================================================

`timescale 1ns/1ps

module tb_kuz_top;

    // ------------------------------------------------------------------------
    // Параметры и тестовые векторы
    // ------------------------------------------------------------------------
    localparam int CLK_PERIOD = 20;     // 50 МГц, как CLOCK_50 на DE2-115
    localparam int N_BLOCKS   = 128;    // блоков за один запуск = глубина RAM и FIFO

    localparam [255:0] KEY1  = 256'h8899AABBCCDDEEFF0011223344556677FEDCBA98765432100123456789ABCDEF;
    localparam [255:0] KEY2  = 256'hFFEEDDCCBBAA998877665544332211001032547698BADCFEEFCDAB8967452301;
    localparam [127:0] BLK_A = 128'h1122334455667700FFEEDDCCBBAA9988;
    localparam [127:0] EXP_A1 = 128'h7F679D90BEBC24305A468D42B9D4EDCD;   // KEY1, BLK_A (пример ГОСТ)
    localparam [127:0] EXP_A2 = 128'h11D2E08D2A7F275CFA6ACCFF1681A48F;   // KEY2, BLK_A
    localparam [127:0] GARBAGE = 128'hFEDCBA98765432100123456789ABCDEF;  // "мусор" для отвергаемой записи в RAM

    // 128 входных блоков и ожидаемые результаты (читаются из файлов)
    logic [127:0] blk_in [0:N_BLOCKS-1];
    logic [127:0] exp1   [0:N_BLOCKS-1];
    logic [127:0] exp2   [0:N_BLOCKS-1];

    logic [127:0] exp_gost [0:N_BLOCKS-1];
    localparam int REF_GOST = 0, REF_K1 = 1, REF_K2 = 2;

    // Байтовые адреса регистров (карта v6)
    localparam [31:0] ADDR_VERSION = 32'h00;
    localparam [31:0] ADDR_RESET   = 32'h04;
    localparam [31:0] ADDR_START   = 32'h08;
    localparam [31:0] ADDR_STATUS  = 32'h0C;
    localparam [31:0] ADDR_ERROR   = 32'h10;
    localparam [31:0] ADDR_KEY0    = 32'h14;
    localparam [31:0] ADDR_TEXT0   = 32'h34;
    localparam [31:0] ADDR_RES0    = 32'h44;
    localparam [31:0] ADDR_RAMADDR = 32'h54;

    // Биты START и ожидаемые значения STATUS
    localparam [31:0] CMD_KEY_START   = 32'h1;
    localparam [31:0] CMD_BLOCK_START = 32'h2;
    localparam [31:0] CMD_FIFO_READ   = 32'h4;
    localparam [31:0] CMD_RAM_WRITE   = 32'h8;
    localparam [31:0] ST_IDLE_EMPTY   = 32'h21;  // READY + FIFO_EMPTY
    localparam [31:0] ST_KEY_OK       = 32'h2D;  // READY + DONE + KEY_READY + FIFO_EMPTY
    localparam [31:0] ST_KEY_BUSY     = 32'h22;  // BUSY + FIFO_EMPTY (сразу после KEY_START)
    localparam [31:0] ST_STREAM_BUSY  = 32'h2A;  // BUSY + KEY_READY + FIFO_EMPTY (сразу после BLOCK_START)
    localparam [31:0] ST_STREAM_DONE  = 32'h4D;  // READY + DONE + KEY_READY + FIFO_FULL

    // ------------------------------------------------------------------------
    // Тактирование, сброс, шина, DUT
    // ------------------------------------------------------------------------
    logic clk   = 1'b0;
    logic rst_n = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    int cyc = 0;                                  // номер текущего такта
    always @(posedge clk) cyc <= cyc + 1;

    avalon_mm_intf avs ();

    logic o_fifo_empty;
    logic o_fifo_full;

    kuz_top dut (
        .i_clk        (clk),
        .i_rst_n      (rst_n),
        .s_avalon     (avs),
        .o_fifo_empty (o_fifo_empty),
        .o_fifo_full  (o_fifo_full)
    );

    initial begin
        avs.read       = 1'b0;
        avs.write      = 1'b0;
        avs.address    = '0;
        avs.writedata  = '0;
        avs.byteenable = 4'hF;
    end

    // ------------------------------------------------------------------------
    // Счётчики и служебные переменные
    // ------------------------------------------------------------------------
    int n_pass   = 0;
    int n_fail   = 0;
    int n_dev    = 0;       // отклонения [MEAS] от модели
    int n_warn   = 0;
    int n_buserr = 0;
    bit init_done = 1'b0;
    bit bus_quiet = 1'b0;
    bit warned_x  = 1'b0;
    bit mon_bulk  = 1'b0;   // 1 - монитор не печатает импульсы команд (массовые операции)

    // Измерения монитора
    int m_ks_cmd, m_busy_rise, m_busy_fall, m_ready_rise, m_keyok_rise, m_key_done;
    int s_c0;                                              // такт импульса BLOCK_START (c0)
    int rr_n, rr_first, rr_last, rr_gap;                   // поток чтения RAM (rd_req)
    int rv_n, rv_first, rv_last, rv_gap;                   // блоки на входе ядра (ram_valid)
    int cv_n, cv_first, cv_last, cv_gap;                   // результаты на выходе ядра (cipher_valid)
    int s_fifo_ne, s_fifo_full, s_done, s_idle;
    int n_ramwr = 0;                                       // импульсов ram_wren
    int n_rwe   = 0;                                       // импульсов result_we
    int n_fr    = 0;                                       // импульсов fifo_rd_en

    // ------------------------------------------------------------------------
    // Имена (для читаемого журнала)
    // ------------------------------------------------------------------------
    function string reg_name(input [31:0] a);
        begin
            case (a)
                32'h00: reg_name = "VERSION";
                32'h04: reg_name = "RESET";
                32'h08: reg_name = "START";
                32'h0C: reg_name = "STATUS";
                32'h10: reg_name = "ERROR";
                32'h14: reg_name = "KEY0";
                32'h18: reg_name = "KEY1";
                32'h1C: reg_name = "KEY2";
                32'h20: reg_name = "KEY3";
                32'h24: reg_name = "KEY4";
                32'h28: reg_name = "KEY5";
                32'h2C: reg_name = "KEY6";
                32'h30: reg_name = "KEY7";
                32'h34: reg_name = "TEXT0";
                32'h38: reg_name = "TEXT1";
                32'h3C: reg_name = "TEXT2";
                32'h40: reg_name = "TEXT3";
                32'h44: reg_name = "RESULT0";
                32'h48: reg_name = "RESULT1";
                32'h4C: reg_name = "RESULT2";
                32'h50: reg_name = "RESULT3";
                32'h54: reg_name = "RAM_ADDR";
                default: reg_name = "(no register)";
            endcase
        end
    endfunction

    function string state_name(input [2:0] s);
        begin
            case (s)
                3'd0: state_name = "IDLE";
                3'd1: state_name = "KEY_GUARD";
                3'd2: state_name = "KEY_WAIT";
                3'd3: state_name = "RAM_WR";
                3'd4: state_name = "RAM_RD";
                3'd5: state_name = "WAIT_CIPH";
                default: state_name = "???";
            endcase
        end
    endfunction

    task automatic print_status(input string tag, input [31:0] st);
        begin
            $display("%s cyc=%0d STATUS=0x%08h  READY=%b BUSY=%b DONE=%b KEY_READY=%b ERR_ANY=%b FIFO_EMPTY=%b FIFO_FULL=%b",
                     tag, cyc, st, st[0], st[1], st[2], st[3], st[4], st[5], st[6]);
        end
    endtask

    task automatic print_error(input string tag, input [31:0] e);
        begin
            $display("%s cyc=%0d ERROR=0x%08h  CMD_WHILE_BUSY=%b KEY_NOT_READY=%b EMPTY_FIFO=%b FULL_FIFO=%b",
                     tag, cyc, e, e[0], e[1], e[2], e[3]);
        end
    endtask

    // ------------------------------------------------------------------------
    // Проверки
    // ------------------------------------------------------------------------
    task automatic check(input string name, input logic cond);
        begin
            if (cond === 1'b1) begin
                n_pass = n_pass + 1;
                $display("[CHK ] PASS  %s", name);
            end else begin
                n_fail = n_fail + 1;
                $display("[CHK ] FAIL  %s", name);
            end
        end
    endtask

    task automatic check32(input string name, input [31:0] got, input [31:0] exp);
        begin
            if (got === exp) begin
                n_pass = n_pass + 1;
                $display("[CHK ] PASS  %s = 0x%08h", name, got);
            end else begin
                n_fail = n_fail + 1;
                $display("[CHK ] FAIL  %s: got 0x%08h, expected 0x%08h", name, got, exp);
            end
        end
    endtask

    task automatic check128(input string name, input [127:0] got, input [127:0] exp);
        begin
            if (got === exp) begin
                n_pass = n_pass + 1;
                $display("[CHK ] PASS  %s = %032h", name, got);
            end else begin
                n_fail = n_fail + 1;
                $display("[CHK ] FAIL  %s:", name);
                $display("[CHK ]       got       %032h", got);
                $display("[CHK ]       expected  %032h", exp);
            end
        end
    endtask

    // ------------------------------------------------------------------------
    // Шина Avalon-MM (ведущий)
    // Запрос выставляется по спадающему фронту (середина такта), готовность
    // (waitrequest) и ответы читаются за 1 нс до переднего фронта. Задача
    // возвращается сразу после принятия записи; для чтения - после получения
    // readdatavalid.
    // ------------------------------------------------------------------------
    task automatic bus_write(input [31:0] addr, input [31:0] data);
        int waits;
        int acc;
        int guard;
        logic got;
        logic [1:0] resp;
        begin
            @(negedge clk);
            avs.address    = addr >> 2;
            avs.writedata  = data;
            avs.byteenable = 4'hF;
            avs.read       = 1'b0;
            avs.write      = 1'b1;
            waits = 0;
            #(CLK_PERIOD/2 - 1);
            while ((avs.waitrequest !== 1'b0) && (waits < 50)) begin
                waits = waits + 1;
                @(negedge clk);
                #(CLK_PERIOD/2 - 1);
            end
            acc  = cyc;
            got  = (avs.writeresponsevalid === 1'b1);
            resp = avs.response;
            if (waits >= 50) begin
                $display("[ERR ] cyc=%0d write %s: waitrequest is never released", cyc, reg_name(addr));
                n_buserr = n_buserr + 1;
            end
            @(posedge clk);
            #1;
            avs.write = 1'b0;
            guard = 0;
            while (!got && (guard < 8)) begin
                @(negedge clk);
                #(CLK_PERIOD/2 - 1);
                got  = (avs.writeresponsevalid === 1'b1);
                resp = avs.response;
                guard = guard + 1;
            end
            if (!got) begin
                $display("[ERR ] cyc=%0d write %s: no writeresponsevalid", cyc, reg_name(addr));
                n_buserr = n_buserr + 1;
            end
            if (!bus_quiet)
                $display("[BUS ] cyc=%0d WR %s (0x%02h) <= 0x%08h  waitrequest_cycles=%0d  response=%0d  resp_after=%0d",
                         acc, reg_name(addr), addr[7:0], data, waits, resp, guard);
        end
    endtask

    task automatic bus_read(input [31:0] addr, output [31:0] data);
        int waits;
        int acc;
        int lat;
        logic ok;
        logic [1:0] resp;
        begin
            @(negedge clk);
            avs.address    = addr >> 2;
            avs.byteenable = 4'hF;
            avs.write      = 1'b0;
            avs.read       = 1'b1;
            waits = 0;
            #(CLK_PERIOD/2 - 1);
            while ((avs.waitrequest !== 1'b0) && (waits < 50)) begin
                waits = waits + 1;
                @(negedge clk);
                #(CLK_PERIOD/2 - 1);
            end
            acc = cyc;
            if (waits >= 50) begin
                $display("[ERR ] cyc=%0d read %s: waitrequest is never released", cyc, reg_name(addr));
                n_buserr = n_buserr + 1;
            end
            @(posedge clk);
            #1;
            avs.read = 1'b0;
            lat = 0;
            ok  = 1'b0;
            while (!ok && (lat < 20)) begin
                @(negedge clk);
                #(CLK_PERIOD/2 - 1);
                lat = lat + 1;
                if (avs.readdatavalid === 1'b1) ok = 1'b1;
            end
            data = avs.readdata;
            resp = avs.response;
            if (!ok) begin
                $display("[ERR ] cyc=%0d read %s: no readdatavalid", cyc, reg_name(addr));
                n_buserr = n_buserr + 1;
            end
            if (!bus_quiet)
                $display("[BUS ] cyc=%0d RD %s (0x%02h) => 0x%08h  waitrequest_cycles=%0d  response=%0d  readdatavalid_after=%0d",
                         acc, reg_name(addr), addr[7:0], data, waits, resp, lat);
        end
    endtask

    task automatic wait_cycles(input int n);
        begin
            repeat (n) @(posedge clk);
        end
    endtask

    task automatic write_key(input [255:0] k);
        int i;
        begin
            for (i = 0; i < 8; i = i + 1) bus_write(ADDR_KEY0 + 4*i, k[32*i +: 32]);
        end
    endtask

    task automatic write_text(input [127:0] t);
        int i;
        begin
            for (i = 0; i < 4; i = i + 1) bus_write(ADDR_TEXT0 + 4*i, t[32*i +: 32]);
        end
    endtask

    task automatic read_text(output [127:0] t);
        int i;
        logic [31:0] w;
        begin
            for (i = 0; i < 4; i = i + 1) begin
                bus_read(ADDR_TEXT0 + 4*i, w);
                t[32*i +: 32] = w;
            end
        end
    endtask

    task automatic read_result(output [127:0] r);
        int i;
        logic [31:0] w;
        begin
            for (i = 0; i < 4; i = i + 1) begin
                bus_read(ADDR_RES0 + 4*i, w);
                r[32*i +: 32] = w;
            end
        end
    endtask

    // Опрос STATUS: ждём (STATUS & mask) == value
    task automatic poll_status(input [31:0] mask, input [31:0] value, input int limit,
                               output logic ok, output [31:0] last);
        int i;
        int c0;
        logic [31:0] st;
        logic [31:0] prev;
        bit first;
        begin
            ok    = 1'b0;
            first = 1'b1;
            prev  = 32'h0;
            st    = 32'h0;
            c0    = cyc;
            bus_quiet = 1'b1;
            for (i = 0; (i < limit) && !ok; i = i + 1) begin
                bus_read(ADDR_STATUS, st);
                if (first || (st !== prev)) begin
                    print_status("[POLL]", st);
                    prev  = st;
                    first = 1'b0;
                end
                if ((st & mask) === value) ok = 1'b1;
            end
            bus_quiet = 1'b0;
            last = st;
            if (ok)
                $display("[POLL] condition (STATUS & 0x%08h) == 0x%08h met: polls %0d, cycles %0d", mask, value, i, cyc - c0);
            else
                $display("[POLL] condition (STATUS & 0x%08h) == 0x%08h NOT MET (timeout): polls %0d, cycles %0d", mask, value, i, cyc - c0);
        end
    endtask

    // Дамп всех регистров
    task automatic dump_regs(input string tag);
        logic [31:0] v;
        logic [255:0] k;
        logic [127:0] t;
        logic [127:0] r;
        int i;
        begin
            bus_quiet = 1'b1;
            $display("[DUMP] ---- %s (cyc=%0d) ----", tag, cyc);
            bus_read(ADDR_VERSION, v); $display("[DUMP] VERSION = 0x%08h", v);
            bus_read(ADDR_RESET,   v); $display("[DUMP] RESET   = 0x%08h  (SOFT_RESET=%b)", v, v[0]);
            bus_read(ADDR_START,   v); $display("[DUMP] START   = 0x%08h  (self-clearing pulses, 0 expected)", v);
            bus_read(ADDR_STATUS,  v); print_status("[DUMP]", v);
            bus_read(ADDR_ERROR,   v); print_error("[DUMP]", v);
            for (i = 0; i < 8; i = i + 1) begin
                bus_read(ADDR_KEY0 + 4*i, v);
                k[32*i +: 32] = v;
            end
            $display("[DUMP] KEY     = %064h  (write-only, 0 expected on read)", k);
            read_text(t);   $display("[DUMP] TEXT    = %032h", t);
            read_result(r); $display("[DUMP] RESULT  = %032h", r);
            bus_read(ADDR_RAMADDR, v); $display("[DUMP] RAM_ADDR = 0x%08h  (only bits [6:0] are stored)", v);
            bus_quiet = 1'b0;
        end
    endtask

    // Снимок внутренних сигналов
    task automatic snap(input string tag);
        begin
            $display("[SNAP] cyc=%0d %s: state=%s rd_cnt=%0d res_cnt=%0d key_ok=%b done=%b busy=%b key_busy=%b key_ready=%b fifo_empty=%b fifo_full=%b rst_core=%b soft_reset=%b",
                     cyc, tag, state_name(dut.ctrl_inst.state), dut.ctrl_inst.rd_cnt, dut.ctrl_inst.res_cnt,
                     dut.key_ok, dut.done, dut.busy,
                     dut.key_busy, dut.key_ready, dut.fifo_empty, dut.fifo_full, dut.rst_core, dut.soft_reset);
        end
    endtask

    // ------------------------------------------------------------------------
    // Монитор внутренних событий (по спадающему фронту: все сигналы устоялись)
    // ------------------------------------------------------------------------
    task automatic meas_reset_key;
        begin
            m_ks_cmd = -1; m_busy_rise = -1; m_busy_fall = -1; m_ready_rise = -1;
            m_keyok_rise = -1; m_key_done = -1;
        end
    endtask

    task automatic meas_reset_stream;
        begin
            s_c0 = -1;
            rr_n = 0; rr_first = -1; rr_last = -1; rr_gap = 0;
            rv_n = 0; rv_first = -1; rv_last = -1; rv_gap = 0;
            cv_n = 0; cv_first = -1; cv_last = -1; cv_gap = 0;
            s_fifo_ne = -1; s_fifo_full = -1; s_done = -1; s_idle = -1;
        end
    endtask

    initial begin
        meas_reset_key;
        meas_reset_stream;
    end

    logic [2:0] p_state;
    logic p_key_busy, p_key_ready, p_key_ok, p_done, p_busy;
    logic p_fifo_empty, p_fifo_full, p_rst_core, p_soft;
    logic p_rd_req, p_ram_valid, p_cipher_valid;

    initial begin
        p_state = 3'bxxx;
        p_key_busy = 1'bx; p_key_ready = 1'bx; p_key_ok = 1'bx; p_done = 1'bx; p_busy = 1'bx;
        p_fifo_empty = 1'bx; p_fifo_full = 1'bx; p_rst_core = 1'bx; p_soft = 1'bx;
        p_rd_req = 1'bx; p_ram_valid = 1'bx; p_cipher_valid = 1'bx;
    end

    always @(negedge clk) begin
        // ---- смена состояния автомата ----
        if (dut.ctrl_inst.state !== p_state) begin
            $display("[EVT ] cyc=%0d STATE %s -> %s", cyc, state_name(p_state), state_name(dut.ctrl_inst.state));
            if ((dut.ctrl_inst.state === 3'd3) && (s_c0 < 0)) s_c0 = cyc - 1;
            if ((dut.ctrl_inst.state === 3'd0) && (p_state === 3'd4) && (s_c0 >= 0) && (s_idle < 0)) s_idle = cyc;
            p_state = dut.ctrl_inst.state;
        end

        // ---- импульсы команд из регистров ----
        if (dut.cmd_key_start === 1'b1) begin
            $display("[EVT ] cyc=%0d PULSE cmd_key_start   (register START.KEY_START)", cyc);
            if (m_ks_cmd < 0) m_ks_cmd = cyc;
        end
        if (dut.cmd_block_start === 1'b1)
            $display("[EVT ] cyc=%0d PULSE cmd_block_start (register START.BLOCK_START)", cyc);
        if ((dut.cmd_fifo_read === 1'b1) && !mon_bulk)
            $display("[EVT ] cyc=%0d PULSE cmd_fifo_read   (register START.FIFO_READ)", cyc);
        if ((dut.cmd_ram_write === 1'b1) && !mon_bulk)
            $display("[EVT ] cyc=%0d PULSE cmd_ram_write   (register START.RAM_WRITE, RAM_ADDR=%0d)", cyc, dut.ram_addr_reg);

        // ---- управление -> ядро ----
        if (dut.key_start === 1'b1)
            $display("[EVT ] cyc=%0d key_start -> kuz_cipher.i_key_start, key=%064h", cyc, dut.key);

        // ---- запись в RAM по команде ----
        if (dut.ram_wren === 1'b1) begin
            n_ramwr = n_ramwr + 1;
            if (!mon_bulk)
                $display("[EVT ] cyc=%0d ram_wren: RAM[%0d] <= %032h", cyc, dut.ram_addr_reg, dut.text);
        end

        // ---- поток: чтение RAM, вход ядра, выход ядра ----
        if (dut.rd_req === 1'b1) begin
            if (s_c0 >= 0) begin
                rr_n = rr_n + 1;
                if (rr_first < 0) rr_first = cyc;
                rr_last = cyc;
            end
        end else if ((s_c0 >= 0) && (rr_n > 0) && (rr_n < N_BLOCKS)) begin
            rr_gap = rr_gap + 1;
        end
        if (dut.rd_req !== p_rd_req) begin
            $display("[EVT ] cyc=%0d rd_req %b -> %b  (RAM read stream; cycles counted so far: %0d)", cyc, p_rd_req, dut.rd_req, rr_n);
            p_rd_req = dut.rd_req;
        end

        if (dut.ram_valid === 1'b1) begin
            if (s_c0 >= 0) begin
                rv_n = rv_n + 1;
                if (rv_first < 0) rv_first = cyc;
                rv_last = cyc;
            end
        end else if ((s_c0 >= 0) && (rv_n > 0) && (rv_n < N_BLOCKS)) begin
            rv_gap = rv_gap + 1;
        end
        if (dut.ram_valid !== p_ram_valid) begin
            if (dut.ram_valid === 1'b1)
                $display("[EVT ] cyc=%0d ram_valid 0 -> 1  (blocks start entering kuz_cipher, first state_in=%032h)", cyc, dut.ram_q);
            else
                $display("[EVT ] cyc=%0d ram_valid %b -> %b  (blocks entered the core so far: %0d)", cyc, p_ram_valid, dut.ram_valid, rv_n);
            p_ram_valid = dut.ram_valid;
        end

        if (dut.cipher_valid === 1'b1) begin
            if (s_c0 >= 0) begin
                cv_n = cv_n + 1;
                if (cv_first < 0) cv_first = cyc;
                cv_last = cyc;
            end
        end else if ((s_c0 >= 0) && (cv_n > 0) && (cv_n < N_BLOCKS)) begin
            cv_gap = cv_gap + 1;
        end
        if (dut.cipher_valid !== p_cipher_valid) begin
            if (dut.cipher_valid === 1'b1)
                $display("[EVT ] cyc=%0d cipher_valid 0 -> 1  (results start leaving the core, first = %032h)", cyc, dut.cipher_data);
            else
                $display("[EVT ] cyc=%0d cipher_valid %b -> %b  (results written to FIFO so far: %0d)", cyc, p_cipher_valid, dut.cipher_valid, cv_n);
            p_cipher_valid = dut.cipher_valid;
        end

        // ---- чтение FIFO ----
        if (dut.fifo_rd_en === 1'b1) begin
            n_fr = n_fr + 1;
            if (!mon_bulk) $display("[EVT ] cyc=%0d fifo_rd_en: word is popped from FIFO", cyc);
        end
        if (dut.result_we === 1'b1) begin
            n_rwe = n_rwe + 1;
            if (!mon_bulk) $display("[EVT ] cyc=%0d result_we: RESULT0..3 <= %032h", cyc, dut.fifo_data);
        end

        // ---- ошибки (импульсы 1 такт) ----
        if (dut.err_cmd_busy === 1'b1)      $display("[EVT ] cyc=%0d ERROR pulse CMD_WHILE_BUSY", cyc);
        if (dut.err_key_not_ready === 1'b1) $display("[EVT ] cyc=%0d ERROR pulse KEY_NOT_READY", cyc);
        if (dut.err_empty_fifo === 1'b1)    $display("[EVT ] cyc=%0d ERROR pulse EMPTY_FIFO", cyc);
        if (dut.err_full_fifo === 1'b1)     $display("[EVT ] cyc=%0d ERROR pulse FULL_FIFO", cyc);

        // ---- уровни (печать при изменении) ----
        if (dut.key_busy !== p_key_busy) begin
            $display("[EVT ] cyc=%0d key_busy  %b -> %b", cyc, p_key_busy, dut.key_busy);
            if ((dut.key_busy === 1'b1) && (m_busy_rise < 0) && (m_ks_cmd >= 0)) m_busy_rise = cyc;
            if ((dut.key_busy === 1'b0) && (m_busy_fall < 0) && (m_busy_rise >= 0)) m_busy_fall = cyc;
            p_key_busy = dut.key_busy;
        end
        if (dut.key_ready !== p_key_ready) begin
            $display("[EVT ] cyc=%0d key_ready %b -> %b", cyc, p_key_ready, dut.key_ready);
            if ((dut.key_ready === 1'b1) && (m_ready_rise < 0) && (m_ks_cmd >= 0)) m_ready_rise = cyc;
            p_key_ready = dut.key_ready;
        end
        if (dut.key_ok !== p_key_ok) begin
            $display("[EVT ] cyc=%0d key_ok    %b -> %b  (STATUS.KEY_READY source)", cyc, p_key_ok, dut.key_ok);
            if ((dut.key_ok === 1'b1) && (m_keyok_rise < 0) && (m_ks_cmd >= 0)) m_keyok_rise = cyc;
            p_key_ok = dut.key_ok;
        end
        if (dut.done !== p_done) begin
            $display("[EVT ] cyc=%0d done      %b -> %b  (STATUS.DONE source)", cyc, p_done, dut.done);
            if ((dut.done === 1'b1) && (m_key_done < 0) && (m_ks_cmd >= 0)) m_key_done = cyc;
            if ((dut.done === 1'b1) && (s_done < 0) && (s_c0 >= 0)) s_done = cyc;
            p_done = dut.done;
        end
        if (dut.busy !== p_busy) begin
            $display("[EVT ] cyc=%0d busy      %b -> %b  (STATUS.BUSY source)", cyc, p_busy, dut.busy);
            p_busy = dut.busy;
        end
        if (dut.fifo_empty !== p_fifo_empty) begin
            $display("[EVT ] cyc=%0d fifo_empty %b -> %b", cyc, p_fifo_empty, dut.fifo_empty);
            if ((dut.fifo_empty === 1'b0) && (s_fifo_ne < 0) && (s_c0 >= 0)) s_fifo_ne = cyc;
            p_fifo_empty = dut.fifo_empty;
        end
        if (dut.fifo_full !== p_fifo_full) begin
            $display("[EVT ] cyc=%0d fifo_full  %b -> %b", cyc, p_fifo_full, dut.fifo_full);
            if ((dut.fifo_full === 1'b1) && (s_fifo_full < 0) && (s_c0 >= 0)) s_fifo_full = cyc;
            p_fifo_full = dut.fifo_full;
        end
        if (dut.rst_core !== p_rst_core) begin
            $display("[EVT ] cyc=%0d rst_core   %b -> %b  (control logic reset)", cyc, p_rst_core, dut.rst_core);
            p_rst_core = dut.rst_core;
        end
        if (dut.soft_reset !== p_soft) begin
            $display("[EVT ] cyc=%0d soft_reset %b -> %b  (register RESET)", cyc, p_soft, dut.soft_reset);
            p_soft = dut.soft_reset;
        end

        // ---- X на управляющих сигналах после инициализации ----
        if (init_done && !warned_x) begin
            if ((^{dut.ctrl_inst.state, dut.fifo_empty, dut.fifo_full, dut.key_ok, dut.done, dut.busy}) === 1'bx) begin
                $display("[WARN] cyc=%0d X on control signals AFTER init: state=%b fifo_empty=%b fifo_full=%b key_ok=%b done=%b busy=%b",
                         cyc, dut.ctrl_inst.state, dut.fifo_empty, dut.fifo_full, dut.key_ok, dut.done, dut.busy);
                n_warn = n_warn + 1;
                warned_x = 1'b1;
            end
        end
    end

    // ------------------------------------------------------------------------
    // Печать измерений
    // ------------------------------------------------------------------------
    function int dlt(input int ev, input int base);
        begin
            if ((ev < 0) || (base < 0)) dlt = -1000;
            else dlt = ev - base;
        end
    endfunction

    task automatic mline(input string name, input int meas, input int expv);
        begin
            if (meas == -1000) begin
                $display("[MEAS] %s: NOT OBSERVED (expected %0d)", name, expv);
                n_dev = n_dev + 1;
            end else if (meas == expv) begin
                $display("[MEAS] %s = %0d (expected %0d) OK", name, meas, expv);
            end else begin
                $display("[MEAS] %s = %0d (expected %0d) DIFFERS by %0d", name, meas, expv, meas - expv);
                n_dev = n_dev + 1;
            end
        end
    endtask

    task automatic meas_key;
        begin
            $display("[MEAS] ---- key schedule (cycles after the cmd_key_start pulse) ----");
            mline("key_busy 0->1        ", dlt(m_busy_rise,  m_ks_cmd), 1);
            mline("key_busy 1->0        ", dlt(m_busy_fall,  m_ks_cmd), 97);
            mline("key_ready 0->1       ", dlt(m_ready_rise, m_ks_cmd), 97);
            mline("key_ok (ctrl flag)   ", dlt(m_keyok_rise, m_ks_cmd), 98);
            mline("done 0->1            ", dlt(m_key_done,   m_ks_cmd), 98);
            mline("key_busy duration    ", dlt(m_busy_fall, m_busy_rise), 96);
        end
    endtask

    task automatic meas_stream;
        begin
            $display("[MEAS] ---- stream of %0d blocks (cycles after the BLOCK_START pulse c0 = cyc %0d) ----", N_BLOCKS, s_c0);
            mline("rd_req first         ", dlt(rr_first, s_c0), 1);
            mline("rd_req last          ", dlt(rr_last,  s_c0), 128);
            mline("rd_req cycles        ", rr_n,  128);
            mline("rd_req gaps          ", rr_gap, 0);
            mline("ram_valid first      ", dlt(rv_first, s_c0), 3);
            mline("ram_valid last       ", dlt(rv_last,  s_c0), 130);
            mline("ram_valid cycles     ", rv_n,  128);
            mline("ram_valid gaps       ", rv_gap, 0);
            mline("cipher_valid first   ", dlt(cv_first, s_c0), 21);
            mline("cipher_valid last    ", dlt(cv_last,  s_c0), 148);
            mline("cipher_valid cycles  ", cv_n,  128);
            mline("cipher_valid gaps    ", cv_gap, 0);
            mline("fifo_empty 1->0      ", dlt(s_fifo_ne,   s_c0), 22);
            mline("fifo_full 0->1       ", dlt(s_fifo_full, s_c0), 149);
            mline("done 0->1            ", dlt(s_done,      s_c0), 149);
            mline("state -> IDLE        ", dlt(s_idle,      s_c0), 149);
        end
    endtask

    // ------------------------------------------------------------------------
    // Массовые операции
    // ------------------------------------------------------------------------
    // Заполнение RAM: для каждого блока TEXT0..3, RAM_ADDR, RAM_WRITE (6 записей шины)
    task automatic fill_ram;
        int i;
        int c0;
        begin
            mon_bulk  = 1'b1;
            bus_quiet = 1'b1;
            n_ramwr   = 0;
            c0        = cyc;
            for (i = 0; i < N_BLOCKS; i = i + 1) begin
                write_text(blk_in[i]);
                bus_write(ADDR_RAMADDR, i);
                bus_write(ADDR_START, CMD_RAM_WRITE);
                if ((i < 2) || (i == N_BLOCKS - 1))
                    $display("[RAM ] block %0d -> RAM[%0d] = %032h (cyc=%0d)", i, i, blk_in[i], cyc);
            end
            wait_cycles(4);                  // последний импульс RAM_WRITE приходит через такт после записи
            bus_quiet = 1'b0;
            mon_bulk  = 1'b0;
            $display("[RAM ] %0d blocks written in %0d cycles (6 bus writes per block); ram_wren pulses observed: %0d",
                     N_BLOCKS, cyc - c0, n_ramwr);
        end
    endtask

    // Вычитывание FIFO: FIFO_READ, пауза, чтение RESULT0..3, сравнение с выбранным набором в порядке ГОСТ
    task automatic read_all(input int which, output int bad);
        int i;
        int c0;
        logic [127:0] got;
        logic [127:0] expv;
        begin
            bad       = 0;
            n_fr      = 0;
            n_rwe     = 0;
            c0        = cyc;
            mon_bulk  = 1'b1;
            bus_quiet = 1'b1;
            for (i = 0; i < N_BLOCKS; i = i + 1) begin
                bus_write(ADDR_START, CMD_FIFO_READ);
                wait_cycles(3);
                read_result(got);
                case (which)
                    REF_K1:   expv = exp1[i];
                    REF_K2:   expv = exp2[i];
                    REF_GOST: expv = exp_gost[i];
                    default:  expv = 128'bx;
                endcase
                if ((^expv === 1'bx) || (got !== expv)) begin
                    bad = bad + 1;
                    if (bad <= 5) begin
                        $display("[RES ] MISMATCH block %0d: got      %032h", i, got);
                        $display("[RES ]                    expected %032h", expv);
                    end
                end else if ((i < 2) || (i == N_BLOCKS - 1)) begin
                    $display("[RES ] block %0d OK = %032h", i, got);
                end
            end
            wait_cycles(2);
            bus_quiet = 1'b0;
            mon_bulk  = 1'b0;
            $display("[RES ] read-out finished: %0d/%0d blocks correct in %0d cycles (fifo_rd_en pulses %0d, result_we pulses %0d)",
                     N_BLOCKS - bad, N_BLOCKS, cyc - c0, n_fr, n_rwe);
        end
    endtask

    // ------------------------------------------------------------------------
    // Сценарий
    // ------------------------------------------------------------------------
    logic [31:0]  v;
    logic [127:0] r;
    logic [127:0] t;
    logic         ok;
    logic [31:0]  last;
    int           nbad;
    bit           test_passed;

    initial begin
        $display("[INFO] ===== tb_kuz_top (v6): stream of %0d blocks over Avalon-MM =====", N_BLOCKS);
        $display("[INFO] clock %0d ns (%0d MHz); interface address width = %0d bits, writedata = %0d bits",
                 CLK_PERIOD, 1000/CLK_PERIOD, $bits(avs.address), $bits(avs.writedata));
        $display("[INFO] key 1   = %064h", KEY1);
        $display("[INFO] key 2   = %064h", KEY2);

        // ===================================================================
        $display("[TEST] T0: vector files, hardware reset, state BEFORE software init");
        // ===================================================================
        $readmemh("blocks_in.hex", blk_in);
        $readmemh("blocks_out_k1.hex", exp1);
        $readmemh("blocks_out_k2.hex", exp2);
        $readmemh("blocks_out_gost.hex", exp_gost);
        check128("T0 first input is the GOST example", blk_in[0], BLK_A);
        check128("T0 blocks_out_k1[0] is the GOST ciphertext", exp1[0], EXP_A1);
        check128("T0 blocks_out_k2[0] under key 2", exp2[0], EXP_A2);

        rst_n = 1'b0;
        wait_cycles(8);
        rst_n = 1'b1;
        wait_cycles(6);
        bus_read(ADDR_VERSION, v);
        check32("T0 VERSION", v, 32'h0001_0000);
        bus_read(ADDR_STATUS, v);   print_status("[INFO] STATUS before init (X allowed):", v);
        bus_read(ADDR_ERROR,  v);   print_error ("[INFO] ERROR before init (X expected, no reset values):", v);
        bus_read(ADDR_RESET,  v);
        $display("[INFO] RESET readback before init = 0x%08h (X expected: SOFT_RESET has no reset value)", v);
        snap("before init");

        // ===================================================================
        $display("[TEST] T1: software init: SOFT_RESET 1 -> 0, clear ERROR");
        // ===================================================================
        bus_write(ADDR_RESET, 32'h1);
        wait_cycles(4);
        bus_read(ADDR_RESET, v);
        check32("T1 RESET readback after writing 1", v, 32'h1);
        snap("SOFT_RESET=1");
        bus_write(ADDR_RESET, 32'h0);
        wait_cycles(4);
        bus_write(ADDR_ERROR, 32'hF);
        wait_cycles(3);
        bus_read(ADDR_ERROR, v);
        print_error("[INFO] ERROR after clear:", v);
        check32("T1 ERROR after clearing with 0xF", v, 32'h0);
        bus_read(ADDR_STATUS, v);
        print_status("[INFO] STATUS after init:", v);
        check32("T1 STATUS after init (READY + FIFO_EMPTY)", v, ST_IDLE_EMPTY);
        init_done = 1'b1;
        snap("after init");
        dump_regs("after init");

        // ===================================================================
        $display("[TEST] T2: register access (TEXT, RAM_ADDR, write-only KEY, unmapped address)");
        // ===================================================================
        write_text(128'h00112233_44556677_8899AABB_CCDDEEFF);
        read_text(t);
        check128("T2 TEXT0..3: write and read back", t, 128'h00112233_44556677_8899AABB_CCDDEEFF);
        bus_write(ADDR_RAMADDR, 32'h7F);
        bus_read(ADDR_RAMADDR, v);
        check32("T2 RAM_ADDR write 0x7F, read back", v, 32'h7F);
        bus_write(ADDR_RAMADDR, 32'hFF);
        bus_read(ADDR_RAMADDR, v);
        check32("T2 RAM_ADDR write 0xFF: only bits [6:0] are stored", v, 32'h7F);
        bus_write(ADDR_RAMADDR, 32'h0);
        write_key(KEY1);
        bus_read(ADDR_KEY0, v);
        check32("T2 KEY0 on read (write-only)", v, 32'h0);
        bus_read(ADDR_START, v);
        check32("T2 START on read (pulses)", v, 32'h0);
        bus_read(32'h60, v);
        $display("[INFO] read of unmapped address 0x60 => 0x%08h (regblock does not check the address, 0 expected)", v);

        // ===================================================================
        $display("[TEST] T3: key schedule for key 1; STATUS right after the command");
        // ===================================================================
        meas_reset_key;
        write_key(KEY1);
        bus_write(ADDR_START, CMD_KEY_START);
        bus_read(ADDR_STATUS, v);
        print_status("[LAG ] read in the cycle RIGHT AFTER the KEY_START write:", v);
        check32("T3 STATUS right after KEY_START (BUSY=1, no stale window)", v, ST_KEY_BUSY);
        poll_status(32'h0A, 32'h08, 400, ok, last);       // KEY_READY=1, BUSY=0
        check("T3 KEY_READY=1 and BUSY=0 reached", ok);
        wait_cycles(3);
        bus_read(ADDR_STATUS, v);
        check32("T3 STATUS after key schedule", v, ST_KEY_OK);
        meas_key;

        // ===================================================================
        $display("[TEST] T4: fill RAM with %0d blocks through the bus", N_BLOCKS);
        // ===================================================================
        fill_ram;
        check("T4 128 RAM write pulses observed", n_ramwr == N_BLOCKS);
        bus_read(ADDR_ERROR, v);
        check32("T4 ERROR after filling RAM", v, 32'h0);

        // ===================================================================
        $display("[TEST] T5: STREAM of %0d blocks, key 1 (RAM -> core -> FIFO), then read-out over the bus", N_BLOCKS);
        // ===================================================================
        meas_reset_stream;
        bus_write(ADDR_START, CMD_BLOCK_START);
        bus_read(ADDR_STATUS, v);
        print_status("[LAG ] read in the cycle RIGHT AFTER the BLOCK_START write:", v);
        check32("T5 STATUS right after BLOCK_START (BUSY=1, DONE=0, no stale window)", v, ST_STREAM_BUSY);
        bus_read(ADDR_STATUS, v);
        print_status("[LAG ] next read (2 cycles later):", v);
        check32("T5 STATUS 2 cycles later", v, ST_STREAM_BUSY);
        // FIFO_READ, пока первый результат ещё не вышел из ядра: FIFO пуст
        bus_write(ADDR_START, CMD_FIFO_READ);
        wait_cycles(3);
        // RAM_WRITE во время потока: должна быть отвергнута и не испортить блок 100
        write_text(GARBAGE);
        bus_write(ADDR_RAMADDR, 32'd100);
        bus_write(ADDR_START, CMD_RAM_WRITE);
        wait_cycles(4);
        bus_read(ADDR_ERROR, v);
        print_error("[INFO] during the stream:", v);
        check32("T5 ERROR: EMPTY_FIFO + CMD_WHILE_BUSY (RAM_WRITE during the stream)", v, 32'h5);
        bus_write(ADDR_ERROR, 32'h5);
        wait_cycles(3);
        poll_status(32'h06, 32'h04, 300, ok, last);       // DONE=1, BUSY=0
        check("T5 DONE=1 and BUSY=0 reached (stream finished)", ok);
        bus_read(ADDR_STATUS, v);
        print_status("[INFO] after the stream:", v);
        check32("T5 STATUS after the stream (READY, DONE, KEY_READY, FIFO_FULL)", v, ST_STREAM_DONE);
        check("T5 pin o_fifo_full = 1 (all 128 results are in FIFO)", o_fifo_full === 1'b1);
        meas_stream;
        check("T5 rd_req: 128 consecutive RAM read cycles", (rr_n == N_BLOCKS) && (rr_gap == 0));
        check("T5 ram_valid: 128 consecutive blocks fed to the core", (rv_n == N_BLOCKS) && (rv_gap == 0));
        check("T5 cipher_valid: 128 consecutive results written to FIFO", (cv_n == N_BLOCKS) && (cv_gap == 0));
        dump_regs("after the stream");
        // повторный запуск при непустом FIFO
        bus_write(ADDR_START, CMD_BLOCK_START);
        wait_cycles(6);
        bus_read(ADDR_ERROR, v);
        print_error("[INFO] BLOCK_START with non-empty FIFO:", v);
        check32("T5 BLOCK_START with non-empty FIFO: only FULL_FIFO", v, 32'h8);
        bus_read(ADDR_STATUS, v);
        check("T5 after the rejection the device is not busy (BUSY=0)", v[1] === 1'b0);
        bus_write(ADDR_ERROR, 32'h8);
        wait_cycles(3);
        read_all(REF_K1, nbad);
        check("T5 all 128 results match blocks_out_k1.hex (key 1, order preserved)", nbad == 0);
        check("T5 128 fifo_rd_en and 128 result_we pulses", (n_fr == N_BLOCKS) && (n_rwe == N_BLOCKS));
        bus_read(ADDR_STATUS, v);
        check32("T5 STATUS after the read-out (FIFO_EMPTY)", v, ST_KEY_OK);

        // ===================================================================
        $display("[TEST] T6: EMPTY_FIFO (read of an empty FIFO)");
        // ===================================================================
        bus_write(ADDR_START, CMD_FIFO_READ);
        wait_cycles(4);
        bus_read(ADDR_ERROR, v);
        print_error("[INFO]", v);
        check32("T6 ERROR: only EMPTY_FIFO", v, 32'h4);
        read_result(r);
        check128("T6 RESULT unchanged (still the last block of the read-out)", r, exp1[N_BLOCKS-1]);
        bus_write(ADDR_ERROR, 32'h4);
        wait_cycles(3);
        bus_read(ADDR_ERROR, v);
        check32("T6 ERROR after clear", v, 32'h0);

        // ===================================================================
        $display("[TEST] T7: key change (key 2): RAM is NOT rewritten, the stream is run again");
        // ===================================================================
        meas_reset_key;
        write_key(KEY2);
        bus_write(ADDR_START, CMD_KEY_START);
        bus_read(ADDR_STATUS, v);
        print_status("[LAG ] read in the cycle RIGHT AFTER the KEY_START write:", v);
        check32("T7 STATUS right after KEY_START (DONE and KEY_READY already cleared)", v, ST_KEY_BUSY);
        poll_status(32'h0A, 32'h08, 400, ok, last);
        check("T7 key 2 computed", ok);
        meas_key;
        wait_cycles(3);
        meas_reset_stream;
        bus_write(ADDR_START, CMD_BLOCK_START);
        wait_cycles(3);
        poll_status(32'h06, 32'h04, 300, ok, last);
        check("T7 stream finished", ok);
        meas_stream;
        check("T7 stream is continuous (rd_req, ram_valid, cipher_valid)",
              (rr_n == N_BLOCKS) && (rr_gap == 0) && (rv_n == N_BLOCKS) && (rv_gap == 0) && (cv_n == N_BLOCKS) && (cv_gap == 0));
        read_all(REF_K2, nbad);
        check("T7 all 128 results match blocks_out_k2.hex (key 2)", nbad == 0);

        // ===================================================================
        $display("[TEST] T8: soft reset in the middle of the stream, then recovery");
        // ===================================================================
        bus_write(ADDR_START, CMD_BLOCK_START);
        wait_cycles(60);
        bus_write(ADDR_START, CMD_KEY_START);
        wait_cycles(3);
        bus_read(ADDR_ERROR, v);
        check32("T8 KEY_START during the stream: only CMD_WHILE_BUSY", v, 32'h1);
        bus_write(ADDR_ERROR, 32'h1);
        wait_cycles(3);
        snap("before SOFT_RESET (stream in progress)");
        bus_write(ADDR_RESET, 32'h1);
        wait_cycles(4);
        bus_write(ADDR_RESET, 32'h0);
        wait_cycles(50);
        snap("after SOFT_RESET");
        bus_read(ADDR_STATUS, v);
        print_status("[INFO]", v);
        check32("T8 after reset: IDLE, FIFO empty, key cleared", v, ST_IDLE_EMPTY);
        check("T8 FIFO is empty (partial results were dropped)", o_fifo_empty === 1'b1);
        wait_cycles(300);
        check("T8 no late results appear after the reset (FIFO still empty)", o_fifo_empty === 1'b1);
        bus_write(ADDR_START, CMD_BLOCK_START);
        wait_cycles(5);
        bus_read(ADDR_ERROR, v);
        check32("T8 BLOCK_START without key: only KEY_NOT_READY", v, 32'h2);
        bus_write(ADDR_ERROR, 32'h2);
        wait_cycles(3);
        write_key(KEY1);
        bus_write(ADDR_START, CMD_KEY_START);
        wait_cycles(3);
        poll_status(32'h0A, 32'h08, 400, ok, last);
        check("T8 key 1 computed again", ok);
        bus_write(ADDR_START, CMD_BLOCK_START);
        wait_cycles(3);
        poll_status(32'h06, 32'h04, 300, ok, last);
        check("T8 stream finished after recovery", ok);
        read_all(REF_K1, nbad);
        check("T8 all 128 results match blocks_out_k1.hex (RAM survived the soft reset)", nbad == 0);
        $display("[TEST] T9: direct GOST byte order, key 1");
        bus_write(ADDR_START, CMD_BLOCK_START);
        wait_cycles(3);
        poll_status(32'h06, 32'h04, 300, ok, last);
        check("T9 stream finished", ok);
        read_all(REF_GOST, nbad);
        check("T9 all 128 results match blocks_out_gost.hex", nbad == 0);
        snap("end");
        dump_regs("at the end");

        // ===================================================================
        // Итог
        // ===================================================================
        $display("[SUM ] ============================================================");
        $display("[SUM ] checks PASS=%0d  FAIL=%0d", n_pass, n_fail);
        $display("[SUM ] [MEAS] deviations from the model: %0d (not necessarily an error, send the log)", n_dev);
        $display("[SUM ] [WARN] count: %0d,  bus [ERR ] count: %0d", n_warn, n_buserr);
        test_passed = (n_fail == 0) && (n_buserr == 0);
        if (test_passed)
            $display("[SUM ] RESULT: PASS");
        else
            $display("[SUM ] RESULT: FAILED (search the log for FAIL and ERR lines)");
        $display("[SUM ] Send the WHOLE log (console or the transcript file).");
        $stop;
    end

    // ------------------------------------------------------------------------
    // Сторожевой таймер
    // ------------------------------------------------------------------------
    initial begin
        #(CLK_PERIOD * 300000);
        $display("[ERR ] WATCHDOG: test hung (cyc=%0d). Send the log.", cyc);
        $stop;
    end

endmodule
