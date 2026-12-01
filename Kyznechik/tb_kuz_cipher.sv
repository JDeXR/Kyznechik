// ============================================================================
// tb_kuz_cipher.sv  --  системный тест: мастер-ключ + блок -> шифртекст
//
// Ключ 1 и блок A взяты из контрольного примера ГОСТ Р 34.12-2015.
// Дополнительные векторы под двумя ключами рассчитаны программной моделью.
//
// Тесты:
//   1. Блок до готовности ключей отбрасывается (o_valid не выставляется).
//   2. Расчёт ключей: ждём o_key_ready, проверяем K1..K10 (проверка этапа).
//   3. Блок A -> шифртекст из ГОСТ + выходы всех раундов T1..T9 (проверка этапов).
//   4. Поток B, C, (пауза), D -> три результата в том же порядке.
//   5. Смена ключа: o_key_ready/busy, блок во время пересчёта отбрасывается,
//      новые K1..K10, шифртекст блока A под новым ключом.
// Проверки этапов читают внутренние сигналы иерархически (dut.w_keyN,
// dut.kuz_encrypt_inst.round_out[N-1]) - при переименовании сигналов поправить.
// Порядок компиляции: kuz_tables_pkg, kuz_xor, kuz_s_perm, kuz_l_perm,
//   kuz_round, kuz_encrypt, kuz_key_schedule, kuz_cipher, tb_kuz_cipher
// ============================================================================
module tb_kuz_cipher;

    logic         i_clk;
    logic         i_rst_n;
    logic         i_key_start;
    logic [255:0] i_key;
    logic         o_key_busy;
    logic         o_key_ready;
    logic         i_valid;
    logic [127:0] state_in;
    logic         o_valid;
    logic [127:0] state_out;

    int errors = 0;
    int cnt;
    int n_got = 0;
    logic [127:0] r_got [0:7];

    kuz_cipher dut (
        .i_clk       (i_clk),
        .i_rst_n     (i_rst_n),
        .i_key_start (i_key_start),
        .i_key       (i_key),
        .o_key_busy  (o_key_busy),
        .o_key_ready (o_key_ready),
        .i_valid     (i_valid),
        .state_in    (state_in),
        .o_valid     (o_valid),
        .state_out   (state_out)
    );

    // Генератор тактовой частоты (период 10 единиц времени)
    initial begin
        i_clk = 0;
        forever #5 i_clk = ~i_clk;
    end

    // Приёмник результатов: по каждому такту с o_valid = 1 запоминаем state_out
    always @(posedge i_clk) begin
        if (o_valid === 1'b1) begin
            if (n_got < 8) r_got[n_got] = state_out;
            n_got = n_got + 1;
        end
    end

    task automatic chk(
        input string name,
        input logic [127:0] got,
        input logic [127:0] exp
    );
    begin
        if (got !== exp) begin
            errors++;
            $display("FAIL %-10s got=%032h exp=%032h", name, got, exp);
        end
        else begin
            $display("OK   %-10s %032h", name, got);
        end
    end
    endtask

    initial begin
        // Нули и 1 шаг времени - для инициализации массивов PI и L_TAB
        i_rst_n     = 1'b0;
        i_key_start = 1'b0;
        i_key       = 256'h0;
        i_valid     = 1'b0;
        state_in    = 128'h0;
        #1;

        // Сброс на 2 такта
        repeat (2) @(posedge i_clk);
        #1;
        i_rst_n = 1'b1;
        @(posedge i_clk);
        #1;

        // ---- Тест 1: блок до готовности ключей должен быть отброшен ----
        state_in = 128'h1122334455667700FFEEDDCCBBAA9988;
        i_valid  = 1'b1;
        @(posedge i_clk);
        #1;
        i_valid  = 1'b0;
        repeat (30) @(posedge i_clk);
        #1;
        if (n_got != 0) begin
            errors++;
            $display("FAIL: o_valid while key not ready, n_got=%0d", n_got);
        end
        else
            $display("OK   NOKEY      block without key dropped");

        // ---- Тест 2: расчёт раундовых ключей ----
        i_key       = 256'h8899AABBCCDDEEFF0011223344556677FEDCBA98765432100123456789ABCDEF;
        i_key_start = 1'b1;
        @(posedge i_clk);
        #1;
        i_key_start = 1'b0;
        cnt = 0;
        while ((o_key_ready !== 1'b1) && (cnt < 200)) begin
            @(posedge i_clk);
            #1;
            cnt++;
        end
        $display("o_key_ready asserted %0d clocks after key accepted", cnt);
        if (o_key_ready !== 1'b1) begin
            errors++;
            $display("FAIL: o_key_ready not asserted within 200 clocks");
        end
        // проверка этапа: раундовые ключи (K1..K10 из ГОСТ)
        chk("K1", dut.w_key1, 128'h8899AABBCCDDEEFF0011223344556677);
        chk("K2", dut.w_key2, 128'hFEDCBA98765432100123456789ABCDEF);
        chk("K3", dut.w_key3, 128'hDB31485315694343228D6AEF8CC78C44);
        chk("K4", dut.w_key4, 128'h3D4553D8E9CFEC6815EBADC40A9FFD04);
        chk("K5", dut.w_key5, 128'h57646468C44A5E28D3E59246F429F1AC);
        chk("K6", dut.w_key6, 128'hBD079435165C6432B532E82834DA581B);
        chk("K7", dut.w_key7, 128'h51E640757E8745DE705727265A0098B1);
        chk("K8", dut.w_key8, 128'h5A7925017B9FDD3ED72A91A22286F984);
        chk("K9", dut.w_key9, 128'hBB44E25378C73123A5F32F73CDB6E517);
        chk("K10", dut.w_key10, 128'h72E9DD7416BCF45B755DBAA88E4A4043);

        // ---- Тест 3: один блок из ГОСТ ----
        n_got    = 0;
        state_in = 128'h1122334455667700FFEEDDCCBBAA9988;
        i_valid  = 1'b1;
        @(posedge i_clk);
        #1;
        i_valid  = 1'b0;
        repeat (30) @(posedge i_clk);
        #1;
        if (n_got != 1) begin
            errors++;
            $display("FAIL: expected 1 result, n_got=%0d", n_got);
        end
        chk("CIPHER_A", r_got[0], 128'h7F679D90BEBC24305A468D42B9D4EDCD);
        // проверка этапов: state_in всё ещё = A, конвейер установился,
        // выходы раундов равны T1..T9 (T1, T2 - из ГОСТ, T3..T9 - модель)
        chk("T1", dut.kuz_encrypt_inst.round_out[0], 128'hE297B686E355B0A1CF4A2F9249140830);
        chk("T2", dut.kuz_encrypt_inst.round_out[1], 128'h285E497A0862D596B36F4258A1C69072);
        chk("T3", dut.kuz_encrypt_inst.round_out[2], 128'h0187A3A429B567841AD50D29207CC34E);
        chk("T4", dut.kuz_encrypt_inst.round_out[3], 128'hEC9BDBA057D4F4D77C5D70619DCAD206);
        chk("T5", dut.kuz_encrypt_inst.round_out[4], 128'h1357FD11DE9257290C2A1473EB6BCDE1);
        chk("T6", dut.kuz_encrypt_inst.round_out[5], 128'h28AE31E7D4C2354261027EF0B32897DF);
        chk("T7", dut.kuz_encrypt_inst.round_out[6], 128'h07E223D56002C013D3F5E6F714B86D2D);
        chk("T8", dut.kuz_encrypt_inst.round_out[7], 128'hCD8EF6CD97E0E092A8E4CCA61B38BF65);
        chk("T9", dut.kuz_encrypt_inst.round_out[8], 128'h0D8E40E4A800D06B2F1B37EA379EAD8E);

        // ---- Тест 4: поток B, C, пауза, D ----
        n_got    = 0;
        state_in = 128'h00000000000000000000000000000000;
        i_valid  = 1'b1;
        @(posedge i_clk);
        #1;
        state_in = 128'h1032547698BADCFEEFCDAB8967452301;
        @(posedge i_clk);
        #1;
        i_valid  = 1'b0;
        state_in = 128'hEFBEADDEEFBEADDEEFBEADDEEFBEADDE;   // мусор при i_valid = 0
        @(posedge i_clk);
        #1;
        state_in = 128'h0000000000000000FFFFFFFFFFFFFFFF;
        i_valid  = 1'b1;
        @(posedge i_clk);
        #1;
        i_valid  = 1'b0;
        repeat (30) @(posedge i_clk);
        #1;
        if (n_got != 3) begin
            errors++;
            $display("FAIL: expected 3 results, n_got=%0d", n_got);
        end
        chk("CIPHER_B", r_got[0], 128'h94BEC15E269CF1E506F02B994C0A8EA0);
        chk("CIPHER_C", r_got[1], 128'hA7BDE46C87C29A6034B55D7872BE30F7);
        chk("CIPHER_D", r_got[2], 128'h5FD817AD64591897F3566CE2A625C5B7);

        // ---- Тест 5: смена ключа (конвейер пуст) ----
        n_got       = 0;
        i_key       = 256'hFFEEDDCCBBAA998877665544332211001032547698BADCFEEFCDAB8967452301;
        i_key_start = 1'b1;
        @(posedge i_clk);
        #1;
        i_key_start = 1'b0;
        // сразу после приёма: готовность сброшена, расчёт идёт
        if ((o_key_ready !== 1'b0) || (o_key_busy !== 1'b1)) begin
            errors++;
            $display("FAIL: after key start expected ready=0 busy=1, got ready=%b busy=%b", o_key_ready, o_key_busy);
        end
        else
            $display("OK   REKEY      ready=0 busy=1 right after key start");
        // блок во время пересчёта ключей должен быть отброшен
        state_in = 128'h1122334455667700FFEEDDCCBBAA9988;
        i_valid  = 1'b1;
        @(posedge i_clk);
        #1;
        i_valid  = 1'b0;
        cnt = 0;
        while ((o_key_ready !== 1'b1) && (cnt < 200)) begin
            @(posedge i_clk);
            #1;
            cnt++;
        end
        $display("o_key_ready asserted %0d clocks after new key accepted", cnt);
        if (o_key_ready !== 1'b1) begin
            errors++;
            $display("FAIL: o_key_ready not asserted within 200 clocks (new key)");
        end
        if (n_got != 0) begin
            errors++;
            $display("FAIL: block during key calculation not dropped, n_got=%0d", n_got);
        end
        else
            $display("OK   BUSYDROP   block during key calculation dropped");
        // новые раундовые ключи (модель)
        chk("NK1", dut.w_key1, 128'hFFEEDDCCBBAA99887766554433221100);
        chk("NK2", dut.w_key2, 128'h1032547698BADCFEEFCDAB8967452301);
        chk("NK3", dut.w_key3, 128'h41FA7314E52056CC08D190270611DCCA);
        chk("NK4", dut.w_key4, 128'h7C309C0822C94CA26268382C76267C44);
        chk("NK5", dut.w_key5, 128'h9112450AA9B700AB31D078E0A6F5AE40);
        chk("NK6", dut.w_key6, 128'h24E03797ABD1C27095A39CC4FD560A28);
        chk("NK7", dut.w_key7, 128'hFD79F425745A2733B51311B5A101B642);
        chk("NK8", dut.w_key8, 128'h1C24BCEA5B4599CBCEF748AC17B82E73);
        chk("NK9", dut.w_key9, 128'h37DC23005F4F53FA3C9BEB4E8F0CF7A6);
        chk("NK10", dut.w_key10, 128'h1A5F3F39AB81937383EBCE945A0AA226);

        // блок A под новым ключом
        i_valid  = 1'b1;
        @(posedge i_clk);
        #1;
        i_valid  = 1'b0;
        repeat (30) @(posedge i_clk);
        #1;
        if (n_got != 1) begin
            errors++;
            $display("FAIL: expected 1 result under new key, n_got=%0d", n_got);
        end
        chk("CIPHER_A2", r_got[0], 128'h11D2E08D2A7F275CFA6ACCFF1681A48F);

        if (errors == 0)
            $display("PASS");
        else
            $display("FAILED: errors=%0d", errors);

        $stop;
    end

endmodule
