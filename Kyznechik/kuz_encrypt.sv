// ============================================================================
// kuz_encrypt.sv  --  шифрование одного блока Кузнечиком (ГОСТ Р 34.12-2015)
//
// Структура (полностью развёрнутый конвейер):
//   раунды 1..9 : X[Ki] -> S -> L   (9 модулей kuz_round, ключи K1..K9)
//   раунд  10   : только X[K10]     (без S и L, по ГОСТ)
//
// Задержка: каждый kuz_round даёт 2 такта (регистр после S и после L),
//              итого 9 * 2 = 18 тактов. Финальный XOR комбинационный.
//              После заполнения конвейера на выход выдаётся 1 блок за такт.
//
// Блоки и раундовые ключи записаны в порядке ГОСТ, a15 = data[127:120].
//
// Имена для отладки и тестбенчей (индекс массива = номер раунда - 1):
//   round_out[0] = T1 ... round_out[8] = T9  (T10 = state_out)
//   экземпляры раундов: gen_rounds[0].kuz_round_inst ... gen_rounds[8].kuz_round_inst
//
// Раундовые ключи приходят снаружи (отдельными портами i_key1..i_key10).
// ============================================================================
module kuz_encrypt (
    input  logic         i_clk,
    input  logic [127:0] state_in,    // открытый текст T
    input  logic [127:0] i_key1,
    input  logic [127:0] i_key2,
    input  logic [127:0] i_key3,
    input  logic [127:0] i_key4,
    input  logic [127:0] i_key5,
    input  logic [127:0] i_key6,
    input  logic [127:0] i_key7,
    input  logic [127:0] i_key8,
    input  logic [127:0] i_key9,
    input  logic [127:0] i_key10,
    output logic [127:0] state_out    // шифртекст T10
);

    // Массивы сигналов по раундам (неупакованные массивы - самый
    // консервативный вариант для Quartus II 9.1 / ModelSim 6.5b)
    logic [127:0] round_in   [0:8];   // вход раунда N+1
    logic [127:0] round_out  [0:8];   // выход раунда N+1
    logic [127:0] round_keys [0:8];   // ключи K1..K9

    assign round_keys[0] = i_key1;
    assign round_keys[1] = i_key2;
    assign round_keys[2] = i_key3;
    assign round_keys[3] = i_key4;
    assign round_keys[4] = i_key5;
    assign round_keys[5] = i_key6;
    assign round_keys[6] = i_key7;
    assign round_keys[7] = i_key8;
    assign round_keys[8] = i_key9;

    // ---- Раунды 1..9: X -> S -> L -----------------------------------------
    genvar i;
    generate
        for (i = 0; i < 9; i = i + 1) begin : gen_rounds

            if (i == 0) begin : gen_first_in
                assign round_in[i] = state_in;
            end else begin : gen_next_in
                assign round_in[i] = round_out[i-1];
            end

            kuz_round kuz_round_inst (
                .state_in  (round_in[i]),
                .i_key     (round_keys[i]),
                .i_clk     (i_clk),
                .state_out (round_out[i])
            );

        end
    endgenerate

    // ---- Раунд 10: только XOR с K10 (S и L не применяются) ----------------
    kuz_xor kuz_xor_final_inst (
        .i_data (round_out[8]),
        .i_key  (i_key10),
        .o_data (state_out)
    );

endmodule
