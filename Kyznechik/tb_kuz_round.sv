module tb_kuz_round;

    logic i_clk;
    logic [127:0] state_in;
    logic [127:0] i_key;
    logic [127:0] state_out;

    int errors = 0;

    kuz_round dut (
        .state_in  (state_in),
        .i_key     (i_key),
        .i_clk     (i_clk),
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
            $display("OK %-10s %032h", name, got);
        end
    end
    endtask

    initial begin
        // Сначала сбрасываем входы в 0 и даем симулятору 1 шаг времени 
        // для полной инициализации массивов L_TAB и PI из пакета
        state_in = 128'h0;
        i_key    = 128'h0;
        #1; 

        // Теперь выставляем реальные тестовые векторы ГОСТ Р 34.12-2015
        state_in = 128'h1122334455667700FFEEDDCCBBAA9988;
        i_key    = 128'h8899AABBCCDDEEFF0011223344556677;

        // Ждем 2 полных такта конвейера
        @(posedge i_clk); // 1-й фронт (на 5 ps) -> данные ушли в регистр S-блока
        @(posedge i_clk); // 2-й фронт (на 15 ps) -> данные ушли в регистр L-блока
        #1;               // Шаг вперед (16 ps), чтобы выходы стабильно обновились
        repeat (4) @(posedge i_clk);
        // Проверяем эталонный вектор ГОСТ Кузнечик (XOR -> S -> L)
        chk(
            "ROUND0",
            state_out,
            128'hE297B686E355B0A1CF4A2F9249140830
        );

        if (errors == 0)
            $display("PASS");
        else
            $display("FAILED: errors=%0d", errors);

        $stop;
    end

endmodule
