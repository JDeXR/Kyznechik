module kuz_s_perm (
    input  logic [127:0] i_data,
    input  logic         i_clk,
    output logic [127:0] o_data
);

    // Импорт пакета перенесен внутрь тела модуля
    import kuz_tables_pkg::*;

    // Для последовательного цикла внутри always используем integer
    integer i;

    // Один общий процесс для генерации всех 16 регистров
    always_ff @(posedge i_clk) begin
        for (i = 0; i < 16; i = i + 1) begin
            o_data[8*i +: 8] <= PI[i_data[8*i +: 8]];
        end
    end

endmodule
// структурное описание