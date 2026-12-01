module shrg_delay #(
    parameter int WIDTH = 1,
    parameter int DELAY = 2 // На сколько тактов задерживаем сигнал
) (
    input  logic             i_clk,
    input  logic             i_rst,
    input  logic [WIDTH-1:0] i_data,
    output logic [WIDTH-1:0] o_data
);

    logic [WIDTH-1:0] shift_reg [0:DELAY-1];

    always_ff @(posedge i_clk or posedge i_rst) begin
        if (i_rst) begin
            for (int i = 0; i < DELAY; i++) begin
                shift_reg[i] <= '0;
            end
        end else begin
            shift_reg[0] <= i_data;
            for (int i = 1; i < DELAY; i++) begin
                shift_reg[i] <= shift_reg[i-1];
            end
        end
    end

    // Выходной сигнал — это самый старый элемент на конце линии задержки
    assign o_data = shift_reg[DELAY-1];

endmodule