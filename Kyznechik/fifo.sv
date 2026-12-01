module fifo #(
    parameter int DATA_WIDTH  = 44, 
    parameter int MEM_DEPTH   = 32, // Было 128
    parameter int ADDR_WIDTH  = 5  // Было 7
) (
    input  logic                    i_clk,   // Тактовый сигнал (clk_work)
    input  logic                    i_rst,   // Синхронный сброс
    
    // Интерфейс записи (подключается к выходу блока arifm)
    input  logic                    i_wr_en, // Флаг валидности входных данных
    input  logic signed [DATA_WIDTH-1:0] i_data,  // Входные данные для записи
    
    // Интерфейс чтения (управляется кнопкой/FSM)
    input  logic                    i_rd_en, // Разрешение на чтение из FIFO
    
    // Выходные интерфейсы на GPIO платы
    output logic signed [DATA_WIDTH-1:0] o_data,  // Читаемые данные
    output logic                    o_valid, // Флаг валидности выходных данных
    
    // Служебные флаги состояния
    output logic                    o_empty, // Флаг пустоты буфера
    output logic                    o_full   // Флаг заполнения буфера
);

    // Массив памяти FIFO
    logic signed [DATA_WIDTH-1:0] fifo_mem [0:MEM_DEPTH-1];
    
    // Указатели записи/чтения и счетчик элементов
    logic [ADDR_WIDTH-1:0] wr_ptr;
    logic [ADDR_WIDTH-1:0] rd_ptr;
    logic [ADDR_WIDTH:0]   fifo_count;

    // Формирование флагов состояния на основе счетчика
    assign o_empty = (fifo_count == 0);
    assign o_full  = (fifo_count == MEM_DEPTH);

    // 1. Логика управления счетчиком элементов в FIFO
    always_ff @(posedge i_clk or posedge i_rst) begin
        if (i_rst) begin
            fifo_count <= '0;
        end else begin
            // Проверяем корректность операций с учетом флагов full/empty
            case ({i_wr_en && !o_full, i_rd_en && !o_empty})
                2'b10: fifo_count <= fifo_count + 1'b1; // Только запись
                2'b01: fifo_count <= fifo_count - 1'b1; // Только чтение
                default: ; // 2'b00 (ничего) и 2'b11 (одновременная запись и чтение) — счетчик не меняется
            endcase
        end
    end

    // 2. Логика чтения, записи и обновления указателей адресов
    always_ff @(posedge i_clk or posedge i_rst) begin
        if (i_rst) begin
            wr_ptr  <= '0;
            rd_ptr  <= '0;
            o_data  <= '0;
            o_valid <= 1'b0;
        end else begin
            // Запись в память при наличии wr_en и свободного места
            if (i_wr_en && !o_full) begin
                fifo_mem[wr_ptr] <= i_data;
                wr_ptr           <= wr_ptr + 1'b1;
            end

            // Чтение из памяти при запросе чтения и наличии данных
            if (i_rd_en && !o_empty) begin
                o_data  <= fifo_mem[rd_ptr];
                rd_ptr  <= rd_ptr + 1'b1;
                o_valid <= 1'b1;
            end else begin
                o_valid <= 1'b0; // Если чтение не выполняется, o_valid сбрасывается
            end
        end
    end

endmodule