// ============================================================================
// kuz_shift_reg.sv  --  однобитный сдвиговый регистр глубиной DEPTH тактов
//
//   o_q(t) = i_d(t - DEPTH)   (при DEPTH >= 2)
// Используется для задержки признака валидности блока на латентность конвейера.
// Один always_ff описывает один регистр r_sr.
// ============================================================================
module kuz_shift_reg #(
    parameter DEPTH = 18          // число ступеней, DEPTH >= 2
) (
    input  logic i_clk,
    input  logic i_rst_n,         // синхронный сброс, активный 0
    input  logic i_d,
    output logic o_q
);

    logic [DEPTH-1:0] r_sr;

    always_ff @(posedge i_clk) begin
        if (!i_rst_n)
            r_sr <= {DEPTH{1'b0}};
        else
            r_sr <= {r_sr[DEPTH-2:0], i_d};
    end

    assign o_q = r_sr[DEPTH-1];

endmodule
