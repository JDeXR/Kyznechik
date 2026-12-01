// ============================================================================
// tb_kuz_encrypt.sv  --  тест полного шифрования блока (9 раундов LSX + X[K10])
//
// Контрольный пример ГОСТ Р 34.12-2015, ключи и состояния всех девяти раундов.
// Латентность 18 тактов; ждём 20 с запасом (вход постоянный).
// ============================================================================
module tb_kuz_encrypt;

    logic         i_clk;
    logic [127:0] state_in;
    logic [127:0] i_key1;
    logic [127:0] i_key2;
    logic [127:0] i_key3;
    logic [127:0] i_key4;
    logic [127:0] i_key5;
    logic [127:0] i_key6;
    logic [127:0] i_key7;
    logic [127:0] i_key8;
    logic [127:0] i_key9;
    logic [127:0] i_key10;
    logic [127:0] state_out;

    int errors = 0;

    kuz_encrypt dut (
        .i_clk     (i_clk),
        .state_in  (state_in),
        .i_key1    (i_key1),
        .i_key2    (i_key2),
        .i_key3    (i_key3),
        .i_key4    (i_key4),
        .i_key5    (i_key5),
        .i_key6    (i_key6),
        .i_key7    (i_key7),
        .i_key8    (i_key8),
        .i_key9    (i_key9),
        .i_key10   (i_key10),
        .state_out (state_out)
    );

    // Генератор тактовой частоты (период 10 единиц времени)
    initial begin
        i_clk = 0;
        forever #5 i_clk = ~i_clk;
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
        // Сначала нули и 1 шаг времени - для инициализации массивов PI и L_TAB
        state_in = 128'h0;
        i_key1   = 128'h0;  i_key2  = 128'h0;  i_key3 = 128'h0;  i_key4 = 128'h0;
        i_key5   = 128'h0;  i_key6  = 128'h0;  i_key7 = 128'h0;  i_key8 = 128'h0;
        i_key9   = 128'h0;  i_key10 = 128'h0;
        #1;

        // Тестовые данные (открытый текст и раундовые ключи K1..K10 из ГОСТ)
        state_in = 128'h1122334455667700FFEEDDCCBBAA9988;
        i_key1   = 128'h8899AABBCCDDEEFF0011223344556677;
        i_key2   = 128'hFEDCBA98765432100123456789ABCDEF;
        i_key3   = 128'hDB31485315694343228D6AEF8CC78C44;
        i_key4   = 128'h3D4553D8E9CFEC6815EBADC40A9FFD04;
        i_key5   = 128'h57646468C44A5E28D3E59246F429F1AC;
        i_key6   = 128'hBD079435165C6432B532E82834DA581B;
        i_key7   = 128'h51E640757E8745DE705727265A0098B1;
        i_key8   = 128'h5A7925017B9FDD3ED72A91A22286F984;
        i_key9   = 128'hBB44E25378C73123A5F32F73CDB6E517;
        i_key10  = 128'h72E9DD7416BCF45B755DBAA88E4A4043;

        // Ждём заполнения конвейера: 18 тактов + запас
        repeat (20) @(posedge i_clk);
        #1;

        chk("T1", dut.round_out[0], 128'hE297B686E355B0A1CF4A2F9249140830);
        chk("T2", dut.round_out[1], 128'h285E497A0862D596B36F4258A1C69072);
        chk("T3", dut.round_out[2], 128'h0187A3A429B567841AD50D29207CC34E);   // модель
        chk("T4", dut.round_out[3], 128'hEC9BDBA057D4F4D77C5D70619DCAD206);   // модель
        chk("T5", dut.round_out[4], 128'h1357FD11DE9257290C2A1473EB6BCDE1);   // модель
        chk("T6", dut.round_out[5], 128'h28AE31E7D4C2354261027EF0B32897DF);   // модель
        chk("T7", dut.round_out[6], 128'h07E223D56002C013D3F5E6F714B86D2D);   // модель
        chk("T8", dut.round_out[7], 128'hCD8EF6CD97E0E092A8E4CCA61B38BF65);   // модель
        chk("T9", dut.round_out[8], 128'h0D8E40E4A800D06B2F1B37EA379EAD8E);   // модель
        chk("CIPHER", state_out, 128'h7F679D90BEBC24305A468D42B9D4EDCD);

        if (errors == 0)
            $display("PASS");
        else
            $display("FAILED: errors=%0d", errors);

        $stop;
    end

endmodule
