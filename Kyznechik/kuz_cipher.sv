// ============================================================================
// kuz_cipher.sv  --  Кузнечик (ГОСТ Р 34.12-2015): мастер-ключ + блок -> шифртекст
//
// Состав:
//   kuz_key_schedule : мастер-ключ (256 бит) -> раундовые ключи K1..K10
//   kuz_encrypt      : 9 раундов X-S-L + финальный X[K10]
//   kuz_shift_reg    : сдвиговый регистр признака валидности блока (18 тактов)
//
// Порядок работы:
//   1. Подать i_key и импульс i_key_start (1 такт).
//   2. Дождаться o_key_ready = 1 (96 тактов после приёма ключа).
//   3. Подавать блоки: state_in + i_valid = 1. Блоки можно подавать КАЖДЫЙ
//      такт подряд; через 18 тактов на выходе появляется o_valid = 1 и
//      шифртекст в state_out (порядок блоков сохраняется).
//
// ============================================================================
module kuz_cipher (
    input  logic         i_clk,
    input  logic         i_rst_n,       // синхронный сброс, активный 0

    // ---- ключ ----
    input  logic         i_key_start,   // импульс 1 такт: принять i_key
    input  logic [255:0] i_key,         // мастер-ключ {K1, K2}
    output logic         o_key_busy,    // 1 - идёт расчёт раундовых ключей
    output logic         o_key_ready,   // 1 - ключи готовы

    // ---- данные ----
    input  logic         i_valid,       // 1 - на state_in новый блок
    input  logic [127:0] state_in,      // открытый текст
    output logic         o_valid,       // 1 - на state_out валидный шифртекст
    output logic [127:0] state_out      // шифртекст
);

    // Раундовые ключи
    logic [127:0] w_key1;
    logic [127:0] w_key2;
    logic [127:0] w_key3;
    logic [127:0] w_key4;
    logic [127:0] w_key5;
    logic [127:0] w_key6;
    logic [127:0] w_key7;
    logic [127:0] w_key8;
    logic [127:0] w_key9;
    logic [127:0] w_key10;

    // Блок считается валидным, только если ключи готовы
    logic         w_vld_in;

    kuz_key_schedule kuz_key_schedule_inst (
        .i_clk   (i_clk),
        .i_rst_n (i_rst_n),
        .i_start (i_key_start),
        .i_key   (i_key),
        .o_key1  (w_key1),
        .o_key2  (w_key2),
        .o_key3  (w_key3),
        .o_key4  (w_key4),
        .o_key5  (w_key5),
        .o_key6  (w_key6),
        .o_key7  (w_key7),
        .o_key8  (w_key8),
        .o_key9  (w_key9),
        .o_key10 (w_key10),
        .o_busy  (o_key_busy),
        .o_done  (o_key_ready)
    );

    kuz_encrypt kuz_encrypt_inst (
        .i_clk     (i_clk),
        .state_in  (state_in),
        .i_key1    (w_key1),
        .i_key2    (w_key2),
        .i_key3    (w_key3),
        .i_key4    (w_key4),
        .i_key5    (w_key5),
        .i_key6    (w_key6),
        .i_key7    (w_key7),
        .i_key8    (w_key8),
        .i_key9    (w_key9),
        .i_key10   (w_key10),
        .state_out (state_out)
    );

    assign w_vld_in = i_valid & o_key_ready;

    // Признак валидности: 18 ступеней = латентность kuz_encrypt
    kuz_shift_reg #(.DEPTH(18)) kuz_vld_sr_inst (
        .i_clk   (i_clk),
        .i_rst_n (i_rst_n),
        .i_d     (w_vld_in),
        .o_q     (o_valid)
    );

endmodule
