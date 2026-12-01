// ============================================================================
// kuz_reg_en.sv  --  регистр с разрешением записи и синхронным сбросом
//
// Один always_ff описывает ровно один регистр (требование структурного стиля).
//   i_rst_n = 0 : o_q <= 0
//   i_en    = 1 : o_q <= i_d
//   иначе       : o_q держит значение
// ============================================================================
module kuz_reg_en #(
    parameter WIDTH = 128
) (
    input  logic             i_clk,
    input  logic             i_rst_n,   // синхронный сброс, активный 0
    input  logic             i_en,      // разрешение записи
    input  logic [WIDTH-1:0] i_d,
    output logic [WIDTH-1:0] o_q
);

    always_ff @(posedge i_clk) begin
        if (!i_rst_n)
            o_q <= {WIDTH{1'b0}};
        else if (i_en)
            o_q <= i_d;
    end

endmodule
