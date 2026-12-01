module kuz_l_perm (
    input  logic [127:0] i_data,
    input  logic         i_clk,
    output logic [127:0] o_data
);

    // В Quartus 9.1 импорт пакета пишется строго ЗДЕСЬ, внутри тела модуля
    import kuz_tables_pkg::*;

    // Железобетонное объявление: 16 раздельных 128-битных строк.
    // Никакой симулятор или синтезатор старой версии тут не запутается.
    logic [127:0] w_lut0,  w_lut1,  w_lut2,  w_lut3;
    logic [127:0] w_lut4,  w_lut5,  w_lut6,  w_lut7;
    logic [127:0] w_lut8,  w_lut9,  w_lut10, w_lut11;
    logic [127:0] w_lut12, w_lut13, w_lut14, w_lut15;

    // Промежуточные уровни XOR-дерева
    logic [127:0] w_lvl1_0, w_lvl1_1, w_lvl1_2, w_lvl1_3;
    logic [127:0] w_lvl1_4, w_lvl1_5, w_lvl1_6, w_lvl1_7;

    logic [127:0] w_lvl2_0, w_lvl2_1, w_lvl2_2, w_lvl2_3;
    
    logic [127:0] w_lvl3_0, w_lvl3_1;
    logic [127:0] w_tree_res;

    // Ярус 0: 16 обращений к предрассчитанной таблице L_TAB
    assign w_lut0  = L_TAB[0][i_data[0   +: 8]];
    assign w_lut1  = L_TAB[1][i_data[8   +: 8]];
    assign w_lut2  = L_TAB[2][i_data[16  +: 8]];
    assign w_lut3  = L_TAB[3][i_data[24  +: 8]];
    assign w_lut4  = L_TAB[4][i_data[32  +: 8]];
    assign w_lut5  = L_TAB[5][i_data[40  +: 8]];
    assign w_lut6  = L_TAB[6][i_data[48  +: 8]];
    assign w_lut7  = L_TAB[7][i_data[56  +: 8]];
    assign w_lut8  = L_TAB[8][i_data[64  +: 8]];
    assign w_lut9  = L_TAB[9][i_data[72  +: 8]];
    assign w_lut10 = L_TAB[10][i_data[80  +: 8]];
    assign w_lut11 = L_TAB[11][i_data[88  +: 8]];
    assign w_lut12 = L_TAB[12][i_data[96  +: 8]];
    assign w_lut13 = L_TAB[13][i_data[104 +: 8]];
    assign w_lut14 = L_TAB[14][i_data[112 +: 8]];
    assign w_lut15 = L_TAB[15][i_data[120 +: 8]];

    // Ярус 1: XOR парных выходов таблиц
    assign w_lvl1_0 = w_lut0  ^ w_lut1;
    assign w_lvl1_1 = w_lut2  ^ w_lut3;
    assign w_lvl1_2 = w_lut4  ^ w_lut5;
    assign w_lvl1_3 = w_lut6  ^ w_lut7;
    assign w_lvl1_4 = w_lut8  ^ w_lut9;
    assign w_lvl1_5 = w_lut10 ^ w_lut11;
    assign w_lvl1_6 = w_lut12 ^ w_lut13;
    assign w_lvl1_7 = w_lut14 ^ w_lut15;

    // Ярус 2
    assign w_lvl2_0 = w_lvl1_0 ^ w_lvl1_1;
    assign w_lvl2_1 = w_lvl1_2 ^ w_lvl1_3;
    assign w_lvl2_2 = w_lvl1_4 ^ w_lvl1_5;
    assign w_lvl2_3 = w_lvl1_6 ^ w_lvl1_7;

    // Ярус 3
    assign w_lvl3_0 = w_lvl2_0 ^ w_lvl2_1;
    assign w_lvl3_1 = w_lvl2_2 ^ w_lvl2_3;

    // Финал дерева
    assign w_tree_res = w_lvl3_0 ^ w_lvl3_1;
    
    always_ff @(posedge i_clk) begin
        o_data <= w_tree_res;
    end

endmodule
// структурное описание


// НЕ РАБОТАЕТ
// module kuz_l_perm (
//     input  logic [127:0] i_data,
//     input  logic         i_clk,
//     output logic [127:0] o_data
// );

//     // В Quartus 9.1 импорт пакета пишется строго ЗДЕСЬ, внутри тела модуля
//     import kuz_tables_pkg::*;

//     logic [127:0] lvl0;   // выходы таблиц
//     logic [127:0] lvl1;
//     logic [127:0] lvl2;
//     logic [127:0] lvl3;

//     // Объявляем переменные генерации отдельно (Quartus 9.1 не примет 'for (genvar i...)' )
//     genvar i;

//     // Ярус 0: 16 обращений к таблицам (по одному на байт входа)
//     generate
//         for (i = 0; i < 16; i = i + 1) begin : g_lut
//             assign lvl0[i] = L_TAB[i][i_data[8*i +: 8]];
//         end
//     endgenerate

//     // Ярусы 1..3: XOR-дерево
//     generate
//         for (i = 0; i < 8; i = i + 1) begin : g_xor1
//             assign lvl1[i] = lvl0[2*i] ^ lvl0[2*i + 1];
//         end
//         for (i = 0; i < 4; i = i + 1) begin : g_xor2
//             assign lvl2[i] = lvl1[2*i] ^ lvl1[2*i + 1];
//         end
//         for (i = 0; i < 2; i = i + 1) begin : g_xor3
//             assign lvl3[i] = lvl2[2*i] ^ lvl2[2*i + 1];
//         end
//     endgenerate

//     always_ff @(posedge i_clk) begin
//         o_data <= lvl3[0] ^ lvl3[1];
//     end

// endmodule