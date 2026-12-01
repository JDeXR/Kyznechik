module ram #(
    parameter int DATA_WIDTH  = 44, 
    parameter int MEM_DEPTH   = 32, // Было 128
    parameter int ADDR_WIDTH  = 5  // Было 7
)(
    // Порт A
    input  logic                    i_clk,
    input  logic [ADDR_WIDTH-1:0]   i_addr_a,
    input  logic [DATA_WIDTH-1:0]   i_data_a,
    input  logic                    i_wren_a,
    output logic [DATA_WIDTH-1:0]   o_q_a,

    // Порт B
    input  logic [ADDR_WIDTH-1:0]   i_addr_b,
    input  logic [DATA_WIDTH-1:0]   i_data_b,
    input  logic                    i_wren_b,
    output logic [DATA_WIDTH-1:0]   o_q_b
);
    logic [DATA_WIDTH-1:0] mem [0:MEM_DEPTH-1];

    // Вспомогательные регистры для двухтактной латентности
    logic [DATA_WIDTH-1:0] q_a_stage1;
    logic [DATA_WIDTH-1:0] q_b_stage1;

    initial begin
        $readmemh("memfile.dat", mem);
        q_a_stage1 = '0;
        q_b_stage1 = '0;
        o_q_a      = '0;
        o_q_b      = '0;
    end

    // Порт A: latency = 2
    always_ff @(posedge i_clk) begin
        if (i_wren_a) begin
            mem[i_addr_a] <= i_data_a;
        end
        q_a_stage1 <= mem[i_addr_a];
        o_q_a      <= q_a_stage1;
    end

    // Порт B: latency = 2
    always_ff @(posedge i_clk) begin
        if (i_wren_b) begin
            mem[i_addr_b] <= i_data_b;
        end
        q_b_stage1 <= mem[i_addr_b];
        o_q_b      <= q_b_stage1;
    end
endmodule