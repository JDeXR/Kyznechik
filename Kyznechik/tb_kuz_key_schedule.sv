// ============================================================================
// tb_kuz_key_schedule.sv  --  тест расчёта раундовых ключей K1..K10
//
// Мастер-ключ и десять раундовых ключей из примера ГОСТ Р 34.12-2015.
// Порядок компиляции: kuz_tables_pkg, kuz_xor, kuz_s_perm, kuz_l_perm,
//                     kuz_key_schedule, tb_kuz_key_schedule
// ============================================================================
module tb_kuz_key_schedule;

    logic         i_clk;
    logic         i_rst_n;
    logic         i_start;
    logic [255:0] i_key;
    logic [127:0] o_key1;
    logic [127:0] o_key2;
    logic [127:0] o_key3;
    logic [127:0] o_key4;
    logic [127:0] o_key5;
    logic [127:0] o_key6;
    logic [127:0] o_key7;
    logic [127:0] o_key8;
    logic [127:0] o_key9;
    logic [127:0] o_key10;
    logic         o_busy;
    logic         o_done;

    int errors = 0;
    int cnt;

    kuz_key_schedule dut (
        .i_clk   (i_clk),
        .i_rst_n (i_rst_n),
        .i_start (i_start),
        .i_key   (i_key),
        .o_key1  (o_key1),
        .o_key2  (o_key2),
        .o_key3  (o_key3),
        .o_key4  (o_key4),
        .o_key5  (o_key5),
        .o_key6  (o_key6),
        .o_key7  (o_key7),
        .o_key8  (o_key8),
        .o_key9  (o_key9),
        .o_key10  (o_key10),
        .o_busy  (o_busy),
        .o_done  (o_done)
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
        i_rst_n = 1'b0;
        i_start = 1'b0;
        i_key   = 256'h0;
        #1;

        // Сброс на 2 такта
        repeat (2) @(posedge i_clk);
        #1;
        i_rst_n = 1'b1;
        @(posedge i_clk);
        #1;

        // Подаём мастер-ключ и импульс start на 1 такт
        i_key   = 256'h8899AABBCCDDEEFF0011223344556677FEDCBA98765432100123456789ABCDEF;
        i_start = 1'b1;
        @(posedge i_clk);
        #1;
        i_start = 1'b0;

        // Ждём o_done (с защитой от зависания)
        cnt = 0;
        while ((o_done !== 1'b1) && (cnt < 200)) begin
            @(posedge i_clk);
            #1;
            cnt++;
        end
        $display("o_done asserted %0d clocks after key accepted", cnt);

        if (o_done !== 1'b1) begin
            errors++;
            $display("FAIL: o_done not asserted within 200 clocks");
        end

        chk("K1", o_key1, 128'h8899AABBCCDDEEFF0011223344556677);
        chk("K2", o_key2, 128'hFEDCBA98765432100123456789ABCDEF);
        chk("K3", o_key3, 128'hDB31485315694343228D6AEF8CC78C44);
        chk("K4", o_key4, 128'h3D4553D8E9CFEC6815EBADC40A9FFD04);
        chk("K5", o_key5, 128'h57646468C44A5E28D3E59246F429F1AC);
        chk("K6", o_key6, 128'hBD079435165C6432B532E82834DA581B);
        chk("K7", o_key7, 128'h51E640757E8745DE705727265A0098B1);
        chk("K8", o_key8, 128'h5A7925017B9FDD3ED72A91A22286F984);
        chk("K9", o_key9, 128'hBB44E25378C73123A5F32F73CDB6E517);
        chk("K10", o_key10, 128'h72E9DD7416BCF45B755DBAA88E4A4043);

        if (errors == 0)
            $display("PASS");
        else
            $display("FAILED: errors=%0d", errors);

        $stop;
    end

endmodule
