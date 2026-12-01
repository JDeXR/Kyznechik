module kuz_xor (
    input  logic [127:0] i_data,   // входной блок
    input  logic [127:0] i_key,    // раундовый ключ
    output logic [127:0] o_data    // i_data ^ i_key
);

    assign o_data = i_data ^ i_key;

endmodule