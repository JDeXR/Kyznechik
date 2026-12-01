module kuz_round(
    input  logic [127:0] state_in,
    input  logic [127:0] i_key,
    input  logic         i_clk,
    output logic [127:0] state_out
);
    logic [127:0] state_xor;
    logic [127:0] state_s_perm;

    kuz_xor kuz_xor_inst (
        .i_data(state_in),
        .i_key(i_key),
        .o_data(state_xor)
    );
    kuz_s_perm kuz_s_perm_inst (
        .i_data(state_xor),
        .i_clk(i_clk),
        .o_data(state_s_perm)
    );
    kuz_l_perm kuz_l_perm_inst (
        .i_data(state_s_perm),
        .i_clk(i_clk),
        .o_data(state_out)
    );

endmodule